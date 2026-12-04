import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import '../../core/constants/api_constants.dart';
import '../../core/layout/responsive_layout.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_page_scaffold.dart';
import '../../core/widgets/app_pressable.dart';
import '../../core/widgets/app_spinner.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/empty_state_view.dart';
import '../../core/widgets/error_state_view.dart';
import '../../core/widgets/stat_metric_card.dart';
import '../../core/widgets/status_badge.dart';
import '../../models/event_model.dart';

class LiveAttendanceScreen extends StatefulWidget {
  final int eventId;
  final String eventTitle;
  final bool canCorrect;
  final List<Map<String, dynamic>>? initialAttendances;
  final List<Map<String, dynamic>>? initialRegistrations;
  final List<Map<String, dynamic>>? initialNeverCheckedIn;
  final Map<String, int>? initialStats;

  const LiveAttendanceScreen({
    super.key,
    required this.eventId,
    required this.eventTitle,
    this.canCorrect = true,
    this.initialAttendances,
    this.initialRegistrations,
    this.initialNeverCheckedIn,
    this.initialStats,
  });

  @override
  State<LiveAttendanceScreen> createState() => _LiveAttendanceScreenState();
}

class _LiveAttendanceScreenState extends State<LiveAttendanceScreen> {
  late final TextEditingController _searchController = TextEditingController();
  late final FocusNode _searchFocus = FocusNode();

  bool _isLoading = true;
  String? _errorMessage;
  String _selectedStatus = 'all';
  List<Map<String, dynamic>> _attendances = [];
  List<Map<String, dynamic>> _neverCheckedIn = [];
  Map<String, int> _summary = {
    'total_checked_in': 0,
    'present': 0,
    'late': 0,
    'walk_in': 0,
    'excused': 0,
    'checked_out': 0,
    'auto_checked_out': 0,
    'never_checked_in_count': 0,
  };

  bool get _hasFixtures =>
      widget.initialAttendances != null ||
      widget.initialStats != null ||
      widget.initialNeverCheckedIn != null;

  @override
  void initState() {
    super.initState();
    if (_hasFixtures) {
      _isLoading = false;
      _attendances = List<Map<String, dynamic>>.from(
        widget.initialAttendances ?? const [],
      );
      _neverCheckedIn = List<Map<String, dynamic>>.from(
        widget.initialNeverCheckedIn ?? const [],
      );
      _summary = _computeSummary(
        _attendances,
        _neverCheckedIn,
        widget.initialStats,
      );
    } else {
      _fetchAttendance();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  static bool _isAutoCheckedOut(Map<String, dynamic> record) {
    final checkoutSource = record['checkout_source']?.toString().toLowerCase();
    return record['auto_checked_out'] == true ||
        record['auto_checked_out'] == 1 ||
        checkoutSource == 'auto' ||
        checkoutSource == 'automatic';
  }

  static bool _hasCheckOut(Map<String, dynamic> record) {
    final raw = record['check_out_time']?.toString() ?? '';
    return raw.trim().isNotEmpty;
  }

  static String _formatTimestamp(String raw) => EventModel.formatTimestamp(raw);

  static Map<String, int> _computeSummary(
    List<Map<String, dynamic>> records,
    List<Map<String, dynamic>> neverCheckedIn, [
    Map<String, int>? overrideStats,
  ]) {
    final checkedOutCount = records.where(_hasCheckOut).length;
    final autoCheckedOutCount = records.where(_isAutoCheckedOut).length;
    if (overrideStats != null) {
      return {
        'total_checked_in': overrideStats['total_checked_in'] ?? records.length,
        'present': overrideStats['present'] ?? 0,
        'late': overrideStats['late'] ?? 0,
        'walk_in': overrideStats['walk_in'] ?? 0,
        'excused': overrideStats['excused'] ?? 0,
        'checked_out': overrideStats['checked_out'] ?? checkedOutCount,
        'auto_checked_out':
            overrideStats['auto_checked_out'] ?? autoCheckedOutCount,
        'never_checked_in_count':
            overrideStats['never_checked_in_count'] ?? neverCheckedIn.length,
      };
    }
    return {
      'total_checked_in': records.length,
      'present':
          records.where((r) => r['status']?.toString() == 'present').length,
      'late': records.where((r) => r['status']?.toString() == 'late').length,
      'walk_in':
          records.where((r) => r['status']?.toString() == 'walk_in').length,
      'excused':
          records.where((r) => r['status']?.toString() == 'excused').length,
      'checked_out': checkedOutCount,
      'auto_checked_out': autoCheckedOutCount,
      'never_checked_in_count': neverCheckedIn.length,
    };
  }

  static List<Map<String, dynamic>> _parseMapList(dynamic raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<void> _fetchAttendance() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final baseParams = <String, String>{'per_page': '100'};
    if (_selectedStatus != 'all' &&
        _selectedStatus != 'never_checked_in' &&
        _selectedStatus != 'auto_checked_out') {
      baseParams['status'] = _selectedStatus;
    }
    final search = _searchController.text.trim();
    if (search.isNotEmpty) {
      baseParams['search'] = search;
    }

    final List<Map<String, dynamic>> allRecords = [];
    List<Map<String, dynamic>> neverCheckedIn = [];
    Map<String, dynamic>? rawSummary;
    bool firstPageSucceeded = false;
    String? failureMessage;

    int page = 1;
    const int maxPages = 50;
    while (page <= maxPages) {
      final queryParams = <String, String>{
        ...baseParams,
        'page': '$page',
      };
      final response = await ApiClient().get(
        ApiConstants.eventAttendance(widget.eventId),
        queryParams: queryParams,
      );
      if (!mounted) return;

      if (!response.success) {
        failureMessage =
            response.message ?? 'Failed to load attendance records.';
        break;
      }

      firstPageSucceeded = true;
      List<Map<String, dynamic>> pageRecords = [];
      final rawBody = response.rawBody;
      if (rawBody != null) {
        if (rawSummary == null && rawBody['summary'] is Map) {
          rawSummary = Map<String, dynamic>.from(rawBody['summary'] as Map);
        }
        if (neverCheckedIn.isEmpty && rawBody['never_checked_in'] is List) {
          neverCheckedIn = _parseMapList(rawBody['never_checked_in']);
        }
      }

      if (response.data is List) {
        pageRecords = _parseMapList(response.data);
      } else if (response.data is Map) {
        final dataMap = Map<String, dynamic>.from(response.data as Map);
        if (dataMap['items'] is List) {
          pageRecords = _parseMapList(dataMap['items']);
        } else if (dataMap['data'] is List) {
          pageRecords = _parseMapList(dataMap['data']);
        }
        if (rawSummary == null && dataMap['summary'] is Map) {
          rawSummary = Map<String, dynamic>.from(dataMap['summary'] as Map);
        }
        if (neverCheckedIn.isEmpty && dataMap['never_checked_in'] is List) {
          neverCheckedIn = _parseMapList(dataMap['never_checked_in']);
        }
      }

      if (neverCheckedIn.isEmpty &&
          rawSummary != null &&
          rawSummary['never_checked_in'] is List) {
        neverCheckedIn = _parseMapList(rawSummary['never_checked_in']);
      }

      allRecords.addAll(pageRecords);

      final meta = rawBody?['meta'];
      if (meta is! Map) break;
      final currentPage = (meta['current_page'] as num?)?.toInt() ?? page;
      final lastPage = (meta['last_page'] as num?)?.toInt() ?? currentPage;
      if (currentPage >= lastPage || pageRecords.isEmpty) {
        break;
      }
      page++;
    }

    if (!mounted) return;

    setState(() {
      _isLoading = false;
      if (firstPageSucceeded) {
        _attendances = allRecords;
        _neverCheckedIn = neverCheckedIn;

        if (rawSummary != null) {
          final computed = _computeSummary(allRecords, neverCheckedIn);
          _summary = {
            'total_checked_in':
                (rawSummary['total_checked_in'] as num?)?.toInt() ??
                    computed['total_checked_in']!,
            'present': (rawSummary['present'] as num?)?.toInt() ?? 0,
            'late': (rawSummary['late'] as num?)?.toInt() ?? 0,
            'walk_in': (rawSummary['walk_in'] as num?)?.toInt() ?? 0,
            'excused': (rawSummary['excused'] as num?)?.toInt() ?? 0,
            'checked_out': (rawSummary['checked_out'] as num?)?.toInt() ??
                computed['checked_out']!,
            'auto_checked_out':
                (rawSummary['auto_checked_out'] as num?)?.toInt() ??
                    computed['auto_checked_out']!,
            'never_checked_in_count':
                (rawSummary['never_checked_in_count'] as num?)?.toInt() ??
                    neverCheckedIn.length,
          };
        } else if (_selectedStatus == 'all' && search.isEmpty) {
          _summary = _computeSummary(allRecords, neverCheckedIn);
        }
      } else if (_attendances.isEmpty && _neverCheckedIn.isEmpty) {
        _errorMessage =
            failureMessage ?? 'Failed to load attendance records.';
      }
    });
  }

  List<Map<String, dynamic>> get _filteredAttendances {
    if (_selectedStatus == 'never_checked_in') return const [];
    final query = _searchController.text.trim().toLowerCase();
    return _attendances.where((record) {
      final status = record['status']?.toString().toLowerCase() ?? 'present';
      final matchesStatus = switch (_selectedStatus) {
        'all' => true,
        'auto_checked_out' => _isAutoCheckedOut(record),
        _ => status == _selectedStatus,
      };
      if (!matchesStatus) return false;
      if (query.isEmpty) return true;
      final student = (record['student'] as Map<String, dynamic>?) ?? {};
      final fullName = _resolveStudentName(student).toLowerCase();
      final studentId =
          student['student_id_number']?.toString().toLowerCase() ?? '';
      final course = student['course']?.toString().toLowerCase() ?? '';
      return fullName.contains(query) ||
          studentId.contains(query) ||
          course.contains(query);
    }).toList();
  }

  List<Map<String, dynamic>> get _filteredNeverCheckedIn {
    if (_selectedStatus != 'all' && _selectedStatus != 'never_checked_in') {
      return const [];
    }
    final query = _searchController.text.trim().toLowerCase();
    return _neverCheckedIn.where((entry) {
      if (query.isEmpty) return true;
      final student = entry['student'] is Map
          ? Map<String, dynamic>.from(entry['student'] as Map)
          : entry;
      final fullName = _resolveStudentName(student).toLowerCase();
      final studentId =
          student['student_id_number']?.toString().toLowerCase() ?? '';
      final course = student['course']?.toString().toLowerCase() ?? '';
      return fullName.contains(query) ||
          studentId.contains(query) ||
          course.contains(query);
    }).toList();
  }

  Future<void> _openCorrectDialog(Map<String, dynamic> attendance) async {
    if (!widget.canCorrect) return;
    final attendanceId = (attendance['id'] as num?)?.toInt();
    if (attendanceId == null) return;

    final currentStatus = attendance['status']?.toString() ?? 'present';
    final student = (attendance['student'] as Map<String, dynamic>?) ?? {};
    final studentName = _resolveStudentName(student);

    final result = await showDialog<({String newStatus, String reason})>(
      context: context,
      builder: (_) => _CorrectAttendanceDialog(
        studentName: studentName,
        initialStatus: currentStatus,
      ),
    );

    if (result == null || !mounted) return;

    final response = await ApiClient().put(
      ApiConstants.correctAttendance(attendanceId),
      {
        'new_status': result.newStatus,
        'reason': result.reason,
      },
    );

    if (!mounted) return;

    if (response.success) {
      AppToast.success(
        context,
        response.message ?? 'Attendance status corrected successfully.',
      );
      _fetchAttendance();
    } else {
      AppToast.error(
        context,
        response.message ?? 'Failed to correct attendance status.',
      );
    }
  }

  static String? _extractFirstValidationError(ApiResponse response) {
    final errors = response.errors;
    if (errors != null) {
      for (final value in errors.values) {
        if (value is List && value.isNotEmpty) {
          return value.first.toString();
        }
        if (value is String && value.trim().isNotEmpty) {
          return value.trim();
        }
      }
    }
    return response.message;
  }

  Future<void> _openMarkAttendanceDialog() async {
    if (!widget.canCorrect) return;

    final result = await showDialog<
        ({
          int? studentId,
          String? studentIdNumber,
          String status,
          String reason,
        })>(
      context: context,
      builder: (_) => _MarkAttendanceDialog(
        eventId: widget.eventId,
        initialRegistrations: widget.initialRegistrations,
      ),
    );

    if (result == null || !mounted) return;

    final payload = <String, dynamic>{
      if (result.studentId != null) 'student_id': result.studentId,
      if (result.studentId == null && result.studentIdNumber != null)
        'student_id_number': result.studentIdNumber,
      'status': result.status,
      'reason': result.reason,
    };

    final response = await ApiClient().post(
      ApiConstants.markAttendance(widget.eventId),
      payload,
    );

    if (!mounted) return;

    if (response.success) {
      AppToast.success(
        context,
        response.message ?? 'Student attendance marked successfully.',
      );
      _fetchAttendance();
    } else {
      AppToast.error(
        context,
        _extractFirstValidationError(response) ??
            'Failed to manually mark attendance.',
      );
    }
  }

  static String _resolveStudentName(Map<String, dynamic> student) {
    final full = student['full_name']?.toString().trim() ?? '';
    if (full.isNotEmpty) return full;
    final first = student['first_name']?.toString().trim() ?? '';
    final last = student['last_name']?.toString().trim() ?? '';
    final combined = '$first $last'.trim();
    return combined.isEmpty ? 'Student' : combined;
  }

  @override
  Widget build(BuildContext context) {
    final d = context.design;
    final visibleAttendances = _filteredAttendances;
    final visibleNeverCheckedIn = _filteredNeverCheckedIn;
    final hasAnyVisible =
        visibleAttendances.isNotEmpty || visibleNeverCheckedIn.isNotEmpty;

    return AppPageScaffold(
      title: 'Attendance — ${widget.eventTitle}',
      actions: [
        if (widget.canCorrect)
          IconButton(
            tooltip: 'Mark Student Attendance',
            icon: const Icon(LucideIcons.userPlus, size: 20),
            onPressed: _openMarkAttendanceDialog,
          ),
      ],
      floatingActionButton: widget.canCorrect
          ? FloatingActionButton.extended(
              key: const ValueKey<String>('mark-student-attendance-fab'),
              onPressed: _openMarkAttendanceDialog,
              backgroundColor: d.primary,
              foregroundColor: d.primaryForeground,
              icon: const Icon(LucideIcons.clipboardCheck, size: 20),
              label: const Text('Mark Attendance'),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: _fetchAttendance,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.only(bottom: widget.canCorrect ? 88 : d.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!widget.canCorrect) ...[
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: d.md,
                    vertical: d.sm,
                  ),
                  decoration: BoxDecoration(
                    color: d.selection,
                    borderRadius: BorderRadius.circular(d.radiusControl),
                    border: Border.all(
                      color: d.primary.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        LucideIcons.eye,
                        size: 18,
                        color: d.primary,
                      ),
                      SizedBox(width: d.sm),
                      Expanded(
                        child: Text(
                          'Read-Only View: Attendance corrections are disabled for School Management.',
                          style: d.supporting.copyWith(
                            color: d.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: d.md),
              ],
              _AttendanceSummaryMetricsGrid(summary: _summary),
              SizedBox(height: d.md),
              TextField(
                key: const ValueKey<String>('attendance-search-field'),
                controller: _searchController,
                focusNode: _searchFocus,
                textInputAction: TextInputAction.search,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) {
                  if (!_hasFixtures) {
                    _fetchAttendance();
                  }
                },
                decoration: InputDecoration(
                  hintText: 'Search student name, ID, or course',
                  prefixIcon: const Icon(LucideIcons.search, size: 18),
                  suffixIcon: IconButton(
                    tooltip: 'Search Attendance',
                    icon: const Icon(LucideIcons.arrowRight, size: 18),
                    onPressed: () {
                      if (_hasFixtures) {
                        setState(() {});
                      } else {
                        _fetchAttendance();
                      }
                    },
                  ),
                ),
              ),
              SizedBox(height: d.sm),
              _AttendanceStatusFilterBar(
                selectedStatus: _selectedStatus,
                onSelectStatus: (status) {
                  setState(() => _selectedStatus = status);
                  if (!_hasFixtures) {
                    _fetchAttendance();
                  }
                },
              ),
              SizedBox(height: d.md),
              if (_isLoading && _attendances.isEmpty && _neverCheckedIn.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 48),
                  child: Center(child: AppSpinner()),
                )
              else if (_errorMessage != null &&
                  _attendances.isEmpty &&
                  _neverCheckedIn.isEmpty)
                ErrorStateView(
                  message: _errorMessage!,
                  onRetry: _fetchAttendance,
                )
              else if (!hasAnyVisible)
                EmptyStateView(
                  icon: LucideIcons.clipboardList,
                  title: _selectedStatus == 'never_checked_in'
                      ? 'No absent registered students.'
                      : 'No attendance records found.',
                  message: _selectedStatus == 'never_checked_in'
                      ? 'All registered students have checked in.'
                      : 'Checked-in students and attendance records will appear here.',
                  actionLabel: 'Refresh',
                  onAction: _fetchAttendance,
                )
              else ...[
                if (visibleAttendances.isNotEmpty) ...[
                  if (visibleNeverCheckedIn.isNotEmpty)
                    Padding(
                      padding: EdgeInsets.only(bottom: d.sm),
                      child: Text(
                        'Checked-In Attendees (${visibleAttendances.length})',
                        style: d.sectionTitle,
                      ),
                    ),
                  for (final record in visibleAttendances)
                    _AttendanceRecordCard(
                      record: record,
                      canCorrect: widget.canCorrect,
                      onCorrect: () => _openCorrectDialog(record),
                    ),
                ],
                if (visibleNeverCheckedIn.isNotEmpty) ...[
                  if (visibleAttendances.isNotEmpty) SizedBox(height: d.md),
                  Padding(
                    padding: EdgeInsets.only(bottom: d.sm),
                    child: Row(
                      children: [
                        Icon(
                          LucideIcons.userX,
                          size: 18,
                          color: d.destructive,
                        ),
                        SizedBox(width: d.sm),
                        Expanded(
                          child: Text(
                            'Never Checked In (${visibleNeverCheckedIn.length})',
                            style: d.sectionTitle,
                          ),
                        ),
                      ],
                    ),
                  ),
                  for (final entry in visibleNeverCheckedIn)
                    _NeverCheckedInStudentCard(entry: entry),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _AttendanceSummaryMetricsGrid extends StatelessWidget {
  final Map<String, int> summary;

  const _AttendanceSummaryMetricsGrid({required this.summary});

  @override
  Widget build(BuildContext context) {
    final d = context.design;
    return ResponsiveGrid(
      minItemWidth: 150,
      maxColumns: 4,
      children: [
        StatMetricCard(
          label: 'Checked In',
          value: '${summary['total_checked_in'] ?? 0}',
          icon: LucideIcons.userCheck,
          color: d.primary,
        ),
        StatMetricCard(
          label: 'Present',
          value: '${summary['present'] ?? 0}',
          icon: LucideIcons.circleCheck,
          color: d.success,
        ),
        StatMetricCard(
          label: 'Late',
          value: '${summary['late'] ?? 0}',
          icon: LucideIcons.clock,
          color: d.warning,
        ),
        StatMetricCard(
          label: 'Walk-In',
          value: '${summary['walk_in'] ?? 0}',
          icon: LucideIcons.footprints,
          color: d.information,
        ),
        StatMetricCard(
          label: 'Excused',
          value: '${summary['excused'] ?? 0}',
          icon: LucideIcons.fileCheck,
          color: d.excused,
        ),
        StatMetricCard(
          label: 'Checked Out',
          value: '${summary['checked_out'] ?? 0}',
          icon: LucideIcons.checkCheck,
          color: d.primary,
        ),
        StatMetricCard(
          label: 'Auto Check-Out',
          value: '${summary['auto_checked_out'] ?? 0}',
          icon: LucideIcons.clock,
          color: d.warning,
        ),
        StatMetricCard(
          label: 'Never Checked In',
          value: '${summary['never_checked_in_count'] ?? 0}',
          icon: LucideIcons.userX,
          color: d.destructive,
        ),
      ],
    );
  }
}

class _AttendanceStatusFilterBar extends StatelessWidget {
  final String selectedStatus;
  final ValueChanged<String> onSelectStatus;

  const _AttendanceStatusFilterBar({
    required this.selectedStatus,
    required this.onSelectStatus,
  });

  static const List<({String value, String label})> _filters = [
    (value: 'all', label: 'All'),
    (value: 'present', label: 'Present'),
    (value: 'late', label: 'Late'),
    (value: 'walk_in', label: 'Walk-In'),
    (value: 'excused', label: 'Excused'),
    (value: 'absent', label: 'Absent'),
    (value: 'auto_checked_out', label: 'Auto Check-Out'),
    (value: 'never_checked_in', label: 'Never Checked In'),
  ];

  @override
  Widget build(BuildContext context) {
    final d = context.design;
    return Wrap(
      spacing: d.sm,
      runSpacing: d.xs,
      children: [
        for (final filter in _filters)
          AppPressable(
            key: ValueKey<String>('att-filter-${filter.value}'),
            semanticLabel: filter.label,
            selected: selectedStatus == filter.value,
            onPressed: () => onSelectStatus(filter.value),
            child: Container(
              constraints: const BoxConstraints(minHeight: 36),
              padding: EdgeInsets.symmetric(
                horizontal: d.gap,
                vertical: d.xs + 2,
              ),
              decoration: BoxDecoration(
                color: selectedStatus == filter.value
                    ? (d.isDark ? d.authDark : Colors.black)
                    : d.card,
                borderRadius: BorderRadius.circular(AppRadius.full),
                border: Border.all(
                  color: selectedStatus == filter.value
                      ? (d.isDark ? d.border : Colors.black)
                      : (d.isDark
                          ? d.border
                          : d.authDark.withValues(alpha: 0.08)),
                ),
                boxShadow: [
                  BoxShadow(
                    color: d.authDark.withValues(alpha: 0.03),
                    offset: const Offset(0, 1),
                    blurRadius: 4,
                  ),
                ],
              ),
              child: Text(
                filter.label,
                style: d.badge.copyWith(
                  fontWeight: selectedStatus == filter.value
                      ? FontWeight.w600
                      : FontWeight.normal,
                  color: selectedStatus == filter.value
                      ? (d.isDark ? Colors.black : Colors.white)
                      : d.foreground,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _AttendanceRecordCard extends StatelessWidget {
  final Map<String, dynamic> record;
  final bool canCorrect;
  final VoidCallback onCorrect;

  const _AttendanceRecordCard({
    required this.record,
    required this.canCorrect,
    required this.onCorrect,
  });

  @override
  Widget build(BuildContext context) {
    final d = context.design;
    final recordId = record['id'];
    final student = (record['student'] as Map<String, dynamic>?) ?? {};
    final fullName = _LiveAttendanceScreenState._resolveStudentName(student);
    final studentIdNumber =
        student['student_id_number']?.toString() ?? 'N/A';
    final course = student['course']?.toString() ?? '';
    final status = record['status']?.toString() ?? 'present';
    final checkInRaw = record['check_in_time']?.toString() ?? '';
    final checkOutRaw = record['check_out_time']?.toString() ?? '';
    final checkInFormatted =
        _LiveAttendanceScreenState._formatTimestamp(checkInRaw);
    final checkOutFormatted =
        _LiveAttendanceScreenState._formatTimestamp(checkOutRaw);
    final hasCheckOut = checkOutFormatted.isNotEmpty;
    final autoCheckedOut = _LiveAttendanceScreenState._isAutoCheckedOut(record);

    return Container(
      margin: EdgeInsets.only(bottom: d.gap),
      padding: EdgeInsets.all(d.md),
      decoration: BoxDecoration(
        color: d.card,
        borderRadius: BorderRadius.circular(d.radiusCard),
        border: Border.all(
          color: d.isDark ? d.border : d.authDark.withValues(alpha: 0.08),
        ),
        boxShadow: [
          BoxShadow(
            color: d.authDark.withValues(alpha: 0.04),
            offset: const Offset(0, 2),
            blurRadius: 8,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: d.sm,
            runSpacing: d.xs,
            children: [
              Text(
                fullName,
                style: d.cardTitle,
                softWrap: true,
              ),
              Wrap(
                spacing: d.xs,
                runSpacing: d.xs,
                children: [
                  StatusBadge(status: status),
                  if (hasCheckOut && autoCheckedOut)
                    const StatusBadge(
                      status: 'auto_checked_out',
                      label: 'Auto Check-Out',
                    ),
                ],
              ),
            ],
          ),
          SizedBox(height: d.xs),
          Text(
            'ID: $studentIdNumber${course.isNotEmpty ? ' • $course' : ''}',
            style: d.supporting.copyWith(
              color: d.foreground,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (checkInFormatted.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              'Check-In: $checkInFormatted',
              style: d.supporting,
            ),
          ],
          const SizedBox(height: 2),
          if (!hasCheckOut)
            Text(
              'Check-Out: Not checked out',
              style: d.supporting,
            )
          else if (autoCheckedOut)
            Text(
              'Check-Out: $checkOutFormatted',
              style: d.supporting,
            )
          else
            Wrap(
              spacing: d.sm,
              runSpacing: d.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Check-Out: $checkOutFormatted',
                  style: d.supporting,
                ),
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: d.sm,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: d.selection,
                    borderRadius: BorderRadius.circular(AppRadius.full),
                    border: Border.all(
                      color: d.primary.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Text(
                    'Checked Out (Manual)',
                    style: d.badge.copyWith(color: d.primary),
                  ),
                ),
              ],
            ),
          if (canCorrect) ...[
            SizedBox(height: d.gap),
            Align(
              alignment: Alignment.centerRight,
              child: AppButton(
                key: ValueKey<String>('correct-attendance-$recordId'),
                variant: AppButtonVariant.outline,
                pill: true,
                icon: LucideIcons.pencilLine,
                label: 'Correct Attendance Status',
                onPressed: onCorrect,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _NeverCheckedInStudentCard extends StatelessWidget {
  final Map<String, dynamic> entry;

  const _NeverCheckedInStudentCard({required this.entry});

  @override
  Widget build(BuildContext context) {
    final d = context.design;
    final student = entry['student'] is Map
        ? Map<String, dynamic>.from(entry['student'] as Map)
        : entry;
    final fullName = _LiveAttendanceScreenState._resolveStudentName(student);
    final studentIdNumber =
        student['student_id_number']?.toString() ?? 'N/A';
    final course = student['course']?.toString() ?? '';
    final registeredRaw = entry['registered_at']?.toString() ?? '';
    final registeredFormatted =
        _LiveAttendanceScreenState._formatTimestamp(registeredRaw);

    return Container(
      margin: EdgeInsets.only(bottom: d.gap),
      padding: EdgeInsets.all(d.md),
      decoration: BoxDecoration(
        color: d.card,
        borderRadius: BorderRadius.circular(d.radiusCard),
        border: Border.all(
          color: d.destructive.withValues(alpha: 0.25),
        ),
        boxShadow: [
          BoxShadow(
            color: d.authDark.withValues(alpha: 0.04),
            offset: const Offset(0, 2),
            blurRadius: 8,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: d.sm,
            runSpacing: d.xs,
            children: [
              Text(
                fullName,
                style: d.cardTitle,
                softWrap: true,
              ),
              const StatusBadge(
                status: 'never_checked_in',
                label: 'Never Checked In',
              ),
            ],
          ),
          SizedBox(height: d.xs),
          Text(
            'ID: $studentIdNumber${course.isNotEmpty ? ' • $course' : ''}',
            style: d.supporting.copyWith(
              color: d.foreground,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (registeredFormatted.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              'Registered: $registeredFormatted',
              style: d.supporting,
            ),
          ],
        ],
      ),
    );
  }
}

class _CorrectAttendanceDialog extends StatefulWidget {
  final String studentName;
  final String initialStatus;

  const _CorrectAttendanceDialog({
    required this.studentName,
    required this.initialStatus,
  });

  @override
  State<_CorrectAttendanceDialog> createState() =>
      _CorrectAttendanceDialogState();
}

class _CorrectAttendanceDialogState extends State<_CorrectAttendanceDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _reasonController = TextEditingController();
  late final FocusNode _reasonFocus = FocusNode();
  late String _selectedStatus;
  AutovalidateMode _autovalidateMode = AutovalidateMode.disabled;

  static const List<String> _validStatuses = [
    'present',
    'late',
    'walk_in',
    'excused',
    'absent',
  ];

  @override
  void initState() {
    super.initState();
    _selectedStatus = _validStatuses.contains(widget.initialStatus)
        ? widget.initialStatus
        : 'present';
  }

  @override
  void dispose() {
    _reasonController.dispose();
    _reasonFocus.dispose();
    super.dispose();
  }

  void _submit() {
    final invalid = _formKey.currentState!.validateGranularly();
    if (invalid.isNotEmpty) {
      setState(() => _autovalidateMode = AutovalidateMode.onUserInteraction);
      _reasonFocus.requestFocus();
      return;
    }
    _formKey.currentState!.save();
    Navigator.pop(
      context,
      (newStatus: _selectedStatus, reason: _reasonController.text.trim()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = context.design;
    return AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(d.radiusOverlay),
        side: BorderSide(
          color: d.isDark ? d.border : d.authDark.withValues(alpha: 0.08),
        ),
      ),
      backgroundColor: d.card,
      title: Text('Correct Attendance: ${widget.studentName}'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: FocusTraversalGroup(
          child: AutofillGroup(
            child: Form(
              key: _formKey,
              autovalidateMode: _autovalidateMode,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'New Attendance Status',
                      style: d.supporting.copyWith(
                        color: d.foreground,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SizedBox(height: d.xs),
                    DropdownButtonFormField<String>(
                      key: const ValueKey<String>('correct-status-dropdown'),
                      initialValue: _selectedStatus,
                      decoration: const InputDecoration(
                        helperText: ' ',
                      ),
                      items: _validStatuses
                          .map(
                            (s) => DropdownMenuItem<String>(
                              value: s,
                              child: Text(s.replaceAll('_', ' ').toUpperCase()),
                            ),
                          )
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setState(() => _selectedStatus = val);
                        }
                      },
                    ),
                    SizedBox(height: d.xs),
                    Text(
                      'Correction Reason (Mandatory)',
                      style: d.supporting.copyWith(
                        color: d.foreground,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SizedBox(height: d.xs),
                    TextFormField(
                      key: const ValueKey<String>('correct-reason-field'),
                      controller: _reasonController,
                      focusNode: _reasonFocus,
                      autofocus: true,
                      maxLines: 3,
                      textInputAction: TextInputAction.done,
                      keyboardType: TextInputType.text,
                      autofillHints: const [AutofillHints.name],
                      onFieldSubmitted: (_) => _submit(),
                      decoration: const InputDecoration(
                        hintText: 'Minimum 5 characters explaining the change',
                        helperText:
                            'Logged in audit trail & attendance corrections',
                        helperMaxLines: 2,
                        errorMaxLines: 3,
                      ),
                      validator: (value) {
                        if (value == null || value.trim().length < 5) {
                          return 'Reason must be at least 5 characters.';
                        }
                        return null;
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: d.authDark,
            foregroundColor: d.isDark ? Colors.black : Colors.white,
            shape: const StadiumBorder(),
          ),
          onPressed: _submit,
          child: const Text('Save Correction'),
        ),
      ],
    );
  }
}

class _RegisteredStudentOption {
  final int studentId;
  final String studentIdNumber;
  final String fullName;
  final String registrationStatus;

  const _RegisteredStudentOption({
    required this.studentId,
    required this.studentIdNumber,
    required this.fullName,
    required this.registrationStatus,
  });

  String get displayLabel {
    final idPart =
        studentIdNumber.isNotEmpty ? studentIdNumber : '#$studentId';
    return '$fullName ($idPart)';
  }
}

class _MarkAttendanceDialog extends StatefulWidget {
  final int eventId;
  final List<Map<String, dynamic>>? initialRegistrations;

  const _MarkAttendanceDialog({
    required this.eventId,
    this.initialRegistrations,
  });

  @override
  State<_MarkAttendanceDialog> createState() => _MarkAttendanceDialogState();
}

class _MarkAttendanceDialogState extends State<_MarkAttendanceDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _studentIdController =
      TextEditingController();
  late final TextEditingController _reasonController = TextEditingController();
  late final FocusNode _studentIdFocus = FocusNode();
  late final FocusNode _reasonFocus = FocusNode();

  String _selectedStatus = 'present';
  AutovalidateMode _autovalidateMode = AutovalidateMode.disabled;

  bool _isLoadingRegistrations = false;
  List<_RegisteredStudentOption> _registeredStudents = const [];
  int? _selectedStudentRecordId;

  static const List<String> _validStatuses = [
    'present',
    'late',
    'walk_in',
    'excused',
    'absent',
  ];

  @override
  void initState() {
    super.initState();
    if (widget.initialRegistrations != null) {
      _registeredStudents = _parseRegistrations(widget.initialRegistrations!);
    } else {
      _loadRegisteredStudents();
    }
  }

  List<_RegisteredStudentOption> _parseRegistrations(List<dynamic> rawList) {
    final seenIds = <int>{};
    final options = <_RegisteredStudentOption>[];
    for (final item in rawList) {
      if (item is! Map) continue;
      final reg = Map<String, dynamic>.from(item);
      final regStatus = reg['status']?.toString().toLowerCase() ?? 'registered';
      if (regStatus == 'cancelled') continue;

      final student = reg['student'] is Map
          ? Map<String, dynamic>.from(reg['student'] as Map)
          : const <String, dynamic>{};

      // Always extract the student profile ID (students.id), never reg['id'] or user_id.
      final int? studentId = (student['id'] as num?)?.toInt() ??
          (reg['student_id'] as num?)?.toInt();
      if (studentId == null || studentId < 1 || !seenIds.add(studentId)) {
        continue;
      }

      options.add(
        _RegisteredStudentOption(
          studentId: studentId,
          studentIdNumber:
              student['student_id_number']?.toString().trim() ?? '',
          fullName: _LiveAttendanceScreenState._resolveStudentName(student),
          registrationStatus: regStatus,
        ),
      );
    }
    return options;
  }

  Future<void> _loadRegisteredStudents() async {
    setState(() => _isLoadingRegistrations = true);
    final response = await ApiClient().get(
      ApiConstants.eventRegistrations(widget.eventId),
      queryParams: const {'per_page': '100'},
    );
    if (!mounted) return;
    setState(() {
      _isLoadingRegistrations = false;
      if (response.success && response.data is List) {
        _registeredStudents = _parseRegistrations(response.data as List);
      }
    });
  }

  void _onStudentIdTextChanged(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      if (_selectedStudentRecordId != null) {
        setState(() => _selectedStudentRecordId = null);
      }
      return;
    }

    int? matchedId;
    for (final option in _registeredStudents) {
      if (option.studentIdNumber == trimmed ||
          option.studentId.toString() == trimmed) {
        matchedId = option.studentId;
        break;
      }
    }
    if (matchedId != _selectedStudentRecordId) {
      setState(() => _selectedStudentRecordId = matchedId);
    }
  }

  @override
  void dispose() {
    _studentIdController.dispose();
    _reasonController.dispose();
    _studentIdFocus.dispose();
    _reasonFocus.dispose();
    super.dispose();
  }

  void _submit() {
    final invalid = _formKey.currentState!.validateGranularly();
    if (invalid.isNotEmpty) {
      setState(() => _autovalidateMode = AutovalidateMode.onUserInteraction);
      if (_selectedStudentRecordId == null &&
          _studentIdController.text.trim().isEmpty) {
        _studentIdFocus.requestFocus();
      } else {
        _reasonFocus.requestFocus();
      }
      return;
    }
    _formKey.currentState!.save();
    final trimmed = _studentIdController.text.trim();
    final parsedInt = int.tryParse(trimmed);
    Navigator.pop(
      context,
      (
        studentId: _selectedStudentRecordId ?? parsedInt,
        studentIdNumber: _selectedStudentRecordId == null && parsedInt == null
            ? trimmed
            : null,
        status: _selectedStatus,
        reason: _reasonController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = context.design;
    return AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(d.radiusOverlay),
        side: BorderSide(
          color: d.isDark ? d.border : d.authDark.withValues(alpha: 0.08),
        ),
      ),
      backgroundColor: d.card,
      title: const Text('Mark Student Attendance'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: FocusTraversalGroup(
          child: AutofillGroup(
            child: Form(
              key: _formKey,
              autovalidateMode: _autovalidateMode,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_isLoadingRegistrations) ...[
                      Text(
                        'Loading registered students...',
                        style: d.supporting,
                      ),
                      SizedBox(height: d.sm),
                    ] else if (_registeredStudents.isNotEmpty) ...[
                      Text(
                        'Select Registered Student',
                        style: d.supporting.copyWith(
                          color: d.foreground,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      SizedBox(height: d.xs),
                      DropdownButtonFormField<int>(
                        key: const ValueKey<String>(
                          'mark-registered-student-dropdown',
                        ),
                        initialValue: _selectedStudentRecordId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          hintText: 'Choose an event registrant',
                          prefixIcon: Icon(LucideIcons.users, size: 18),
                          helperText: ' ',
                        ),
                        items: _registeredStudents
                            .map(
                              (opt) => DropdownMenuItem<int>(
                                value: opt.studentId,
                                child: Text(
                                  opt.displayLabel,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (val) {
                          if (val == null) return;
                          final selected = _registeredStudents.firstWhere(
                            (o) => o.studentId == val,
                          );
                          setState(() {
                            _selectedStudentRecordId = val;
                            _studentIdController.text =
                                selected.studentIdNumber.isNotEmpty
                                    ? selected.studentIdNumber
                                    : '$val';
                          });
                        },
                      ),
                      SizedBox(height: d.xs),
                    ],
                    Text(
                      'Student ID Number or Record ID',
                      style: d.supporting.copyWith(
                        color: d.foreground,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SizedBox(height: d.xs),
                    TextFormField(
                      key: const ValueKey<String>('mark-student-id-field'),
                      controller: _studentIdController,
                      focusNode: _studentIdFocus,
                      autofocus: true,
                      textInputAction: TextInputAction.next,
                      keyboardType: TextInputType.text,
                      autofillHints: const [AutofillHints.username],
                      onChanged: _onStudentIdTextChanged,
                      decoration: const InputDecoration(
                        hintText: 'e.g. 20260001 or 1',
                        prefixIcon: Icon(LucideIcons.idCard, size: 18),
                        helperText: ' ',
                        errorMaxLines: 2,
                      ),
                      validator: (value) {
                        if (_selectedStudentRecordId != null) return null;
                        final trimmed = value?.trim() ?? '';
                        if (trimmed.isEmpty) {
                          return 'Select a student or enter a valid Student ID.';
                        }
                        final parsed = int.tryParse(trimmed);
                        if (parsed != null && parsed < 1) {
                          return 'Enter a valid numeric student ID.';
                        }
                        return null;
                      },
                    ),
                    SizedBox(height: d.xs),
                    Text(
                      'Attendance Status',
                      style: d.supporting.copyWith(
                        color: d.foreground,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SizedBox(height: d.xs),
                    DropdownButtonFormField<String>(
                      key: const ValueKey<String>('mark-status-dropdown'),
                      initialValue: _selectedStatus,
                      decoration: const InputDecoration(
                        helperText: ' ',
                      ),
                      items: _validStatuses
                          .map(
                            (s) => DropdownMenuItem<String>(
                              value: s,
                              child: Text(s.replaceAll('_', ' ').toUpperCase()),
                            ),
                          )
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setState(() => _selectedStatus = val);
                        }
                      },
                    ),
                    SizedBox(height: d.xs),
                    Text(
                      'Reason (Mandatory)',
                      style: d.supporting.copyWith(
                        color: d.foreground,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SizedBox(height: d.xs),
                    TextFormField(
                      key: const ValueKey<String>('mark-reason-field'),
                      controller: _reasonController,
                      focusNode: _reasonFocus,
                      maxLines: 2,
                      textInputAction: TextInputAction.done,
                      keyboardType: TextInputType.text,
                      autofillHints: const [AutofillHints.name],
                      onFieldSubmitted: (_) => _submit(),
                      decoration: const InputDecoration(
                        hintText: 'Minimum 5 characters',
                        helperText: ' ',
                        errorMaxLines: 3,
                      ),
                      validator: (value) {
                        if (value == null || value.trim().length < 5) {
                          return 'Reason must be at least 5 characters.';
                        }
                        return null;
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: d.authDark,
            foregroundColor: d.isDark ? Colors.black : Colors.white,
            shape: const StadiumBorder(),
          ),
          onPressed: _submit,
          child: const Text('Mark Attendance'),
        ),
      ],
    );
  }
}
