import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import '../../../core/animations/app_animations.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_spinner.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../models/event_model.dart';

/// Camera-free presentation widget for QR attendance scan results and errors.
class ScanResultContent extends StatelessWidget {
  final Map<String, dynamic>? result;
  final String? errorMessage;
  final String? errorCode;
  final Map<String, dynamic>? duplicateData;
  final String mode;
  final bool isProcessing;
  final VoidCallback onScanNext;
  final VoidCallback? onOpenAttendance;

  const ScanResultContent({
    super.key,
    this.result,
    this.errorMessage,
    this.errorCode,
    this.duplicateData,
    required this.mode,
    this.isProcessing = false,
    required this.onScanNext,
    this.onOpenAttendance,
  });

  static String _resolveInitials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'ST';
    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    return '${parts.first.substring(0, 1)}${parts.last.substring(0, 1)}'
        .toUpperCase();
  }

  static String _formatTimestamp(dynamic raw) => EventModel.formatTimestamp(raw);

  static BoxDecoration _cardDecoration(
    AppDesignTokens d, {
    Color? borderColor,
    double borderWidth = 1.0,
    Color? shadowColor,
  }) {
    return BoxDecoration(
      color: d.card,
      borderRadius: BorderRadius.circular(d.radiusCard),
      border: Border.all(
        color: borderColor ??
            (d.isDark ? d.border : d.authDark.withValues(alpha: 0.08)),
        width: borderWidth,
      ),
      boxShadow: [
        BoxShadow(
          color: shadowColor ?? d.authDark.withValues(alpha: 0.04),
          offset: Offset(0, shadowColor != null ? 4 : 2),
          blurRadius: shadowColor != null ? 12 : 8,
        ),
      ],
    );
  }

  bool get _isDuplicateError =>
      errorCode == 'ERR_DUPLICATE_CHECK_IN' ||
      errorCode == 'ERR_ALREADY_CHECKED_OUT';

  Widget _buildDuplicateCard(BuildContext context, AppDesignTokens d) {
    final isAlreadyCheckedOut = errorCode == 'ERR_ALREADY_CHECKED_OUT';
    final title =
        isAlreadyCheckedOut ? 'Already Checked Out' : 'Already Checked In';
    final badgeLabel =
        isAlreadyCheckedOut ? 'ALREADY CHECKED OUT' : 'ALREADY CHECKED IN';
    final details = duplicateData ?? const <String, dynamic>{};
    final student = details['student'] is Map
        ? Map<String, dynamic>.from(details['student'] as Map)
        : const <String, dynamic>{};
    final studentName = student['full_name']?.toString().trim() ?? '';
    final studentId = student['student_id_number']?.toString().trim() ?? '';
    final checkInTime = _formatTimestamp(details['check_in_time']);
    final checkOutTime = _formatTimestamp(details['check_out_time']);
    final isAutoCheckedOut = details['auto_checked_out'] == true ||
        details['auto_checked_out'] == 1;
    final message = (errorMessage != null && errorMessage!.trim().isNotEmpty)
        ? errorMessage!.trim()
        : (isAlreadyCheckedOut
            ? 'This student has already completed check-out for this event.'
            : 'This student has already checked in for this event.');

    return Semantics(
      container: true,
      liveRegion: true,
      label: '$title: $message',
      child: EntranceFader(
        duration: const Duration(milliseconds: 250),
        offset: const Offset(0.0, 6.0),
        child: Container(
          padding: EdgeInsets.all(d.lg),
          decoration: _cardDecoration(
            d,
            borderColor: d.warning,
            borderWidth: 1.5,
            shadowColor: d.warning.withValues(alpha: 0.12),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: EdgeInsets.all(d.sm),
                    decoration: BoxDecoration(
                      color: d.warningBackground,
                      borderRadius: BorderRadius.circular(d.radiusControl),
                    ),
                    child: Icon(
                      LucideIcons.info,
                      color: d.warning,
                      size: 22,
                    ),
                  ),
                  SizedBox(width: d.gap),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: d.cardTitle, softWrap: true),
                        SizedBox(height: d.xs),
                        StatusBadge(
                          status: 'late',
                          label: badgeLabel,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              SizedBox(height: d.md),
              if (studentName.isNotEmpty) ...[
                Text(
                  studentName,
                  style: d.body.copyWith(fontWeight: FontWeight.w700),
                  softWrap: true,
                ),
                if (studentId.isNotEmpty) ...[
                  SizedBox(height: d.xs),
                  Text(
                    'Student ID: $studentId',
                    style: d.supporting,
                  ),
                ],
                SizedBox(height: d.sm),
              ],
              Text(
                message,
                style: d.body,
                softWrap: true,
              ),
              if (checkInTime.isNotEmpty ||
                  checkOutTime.isNotEmpty ||
                  isAutoCheckedOut) ...[
                SizedBox(height: d.md),
                Container(
                  padding: EdgeInsets.all(d.gap),
                  decoration: BoxDecoration(
                    color: d.warningBackground.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(d.radiusControl),
                    border: Border.all(
                      color: d.warning.withValues(alpha: 0.28),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (isAlreadyCheckedOut && checkOutTime.isNotEmpty) ...[
                        Text(
                          'Check-Out Time: $checkOutTime',
                          style: d.supporting.copyWith(
                            color: d.foreground,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      if (checkInTime.isNotEmpty) ...[
                        if (isAlreadyCheckedOut && checkOutTime.isNotEmpty)
                          SizedBox(height: d.xs),
                        Text(
                          'Check-In Time: $checkInTime',
                          style: d.supporting.copyWith(
                            color: !isAlreadyCheckedOut
                                ? d.foreground
                                : d.mutedForeground,
                            fontWeight: !isAlreadyCheckedOut
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                      ],
                      if (isAlreadyCheckedOut && isAutoCheckedOut) ...[
                        if (checkInTime.isNotEmpty || checkOutTime.isNotEmpty)
                          SizedBox(height: d.xs),
                        Text(
                          'Note: This student was auto-checked out when the event ended.',
                          style: d.supporting.copyWith(
                            color: d.warningForeground,
                            fontWeight: FontWeight.w600,
                          ),
                          softWrap: true,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              SizedBox(height: d.lg),
              AppButton(
                key: const ValueKey<String>('scan-duplicate-next-button'),
                label: 'Scan Next QR Code',
                pill: true,
                icon: LucideIcons.scanLine,
                onPressed: onScanNext,
              ),
              if (onOpenAttendance != null) ...[
                SizedBox(height: d.sm),
                AppButton(
                  label: 'View attendance',
                  variant: AppButtonVariant.outline,
                  pill: true,
                  icon: LucideIcons.clipboardCheck,
                  onPressed: onOpenAttendance,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = context.design;

    if (isProcessing) {
      return Semantics(
        container: true,
        liveRegion: true,
        label: 'Validating QR attendance token with server',
        child: Container(
          padding: EdgeInsets.all(d.lg),
          decoration: _cardDecoration(d),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const AppSpinner(size: 32),
              SizedBox(height: d.md),
              Text(
                'Recording attendance…',
                style: d.cardTitle,
                textAlign: TextAlign.center,
              ),
              SizedBox(height: d.xs),
              Text(
                'Hold steady while the server verifies student registration and eligibility.',
                style: d.supporting,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    if (_isDuplicateError) {
      return _buildDuplicateCard(context, d);
    }

    if (errorMessage != null && errorMessage!.trim().isNotEmpty) {
      return Semantics(
        container: true,
        liveRegion: true,
        label: 'Scan rejected: $errorMessage',
        child: EntranceFader(
          duration: const Duration(milliseconds: 250),
          offset: const Offset(0.0, 6.0),
          child: Container(
            padding: EdgeInsets.all(d.lg),
            decoration: _cardDecoration(
              d,
              borderColor: d.destructive,
              borderWidth: 1.5,
              shadowColor: d.destructive.withValues(alpha: 0.12),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: EdgeInsets.all(d.sm),
                      decoration: BoxDecoration(
                        color: d.dangerBackground,
                        borderRadius: BorderRadius.circular(d.radiusControl),
                      ),
                      child: Icon(
                        LucideIcons.alertCircle,
                        color: d.destructive,
                        size: 22,
                      ),
                    ),
                    SizedBox(width: d.gap),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Scan Rejected', style: d.cardTitle),
                          SizedBox(height: d.xs),
                          const StatusBadge(
                            status: 'rejected',
                            label: 'NOT RECORDED',
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                SizedBox(height: d.md),
                Text(
                  errorMessage!,
                  style: d.body,
                  softWrap: true,
                ),
                SizedBox(height: d.lg),
                AppButton(
                  key: const ValueKey<String>('scan-error-retry-button'),
                  label: 'Scan Next QR Code',
                  pill: true,
                  icon: LucideIcons.scanLine,
                  onPressed: onScanNext,
                ),
                if (onOpenAttendance != null) ...[
                  SizedBox(height: d.sm),
                  AppButton(
                    label: 'View attendance',
                    variant: AppButtonVariant.outline,
                    pill: true,
                    icon: LucideIcons.clipboardCheck,
                    onPressed: onOpenAttendance,
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    if (result == null) {
      final idleTitle = switch (mode) {
        'check_out' => 'Ready for Check-Out Scan',
        'check_in' => 'Ready for Check-In Scan',
        _ => 'Ready for Auto Scan (In / Out)',
      };
      final idleSubtitle = mode == 'auto'
          ? 'Align the student’s permanent 64-character QR code inside the reticle. First scan checks in; second scan checks out.'
          : 'Align the student’s permanent 64-character QR code inside the reticle. Verify their identity card after each scan.';

      return Container(
        padding: EdgeInsets.all(d.lg),
        decoration: _cardDecoration(d),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              idleTitle,
              style: d.cardTitle,
            ),
            SizedBox(height: d.xs),
            Text(
              idleSubtitle,
              style: d.supporting,
            ),
          ],
        ),
      );
    }

    final data = result!;
    final student = (data['student'] as Map<String, dynamic>?) ?? {};
    final fullName = student['full_name']?.toString().trim().isNotEmpty == true
        ? student['full_name'].toString().trim()
        : 'Student';
    final studentIdNumber =
        student['student_id_number']?.toString().trim().isNotEmpty == true
            ? student['student_id_number'].toString().trim()
            : 'N/A';
    final course = student['course']?.toString().trim() ?? '';
    final yearLevel = student['year_level']?.toString().trim() ?? '';
    final section = student['section']?.toString().trim() ?? '';
    final photoUrl = student['profile_photo_url']?.toString().trim();

    final academicParts = [
      if (course.isNotEmpty) course,
      if (yearLevel.isNotEmpty) yearLevel,
      if (section.isNotEmpty) 'Sec $section',
    ].join(' • ');

    final rawStatus = (data['status'] ?? 'present').toString();
    final statusUpper = rawStatus.replaceAll('_', ' ').toUpperCase();
    final isCheckOut = data['action'] == 'checked_out' ||
        data['mode'] == 'check_out' ||
        (mode == 'check_out' && data['action'] != 'checked_in');
    final successHeadline =
        isCheckOut ? 'Checked out successfully.' : 'Checked in successfully.';
    final checkInTime = _formatTimestamp(data['check_in_time']);
    final checkOutTime = _formatTimestamp(data['check_out_time']);
    final primaryTimestamp = isCheckOut
        ? (checkOutTime.isNotEmpty
            ? checkOutTime
            : (checkInTime.isNotEmpty ? checkInTime : 'N/A'))
        : (checkInTime.isNotEmpty ? checkInTime : 'N/A');
    final timeLabel = isCheckOut ? 'Check-Out Time' : 'Check-In Time';

    return Semantics(
      container: true,
      liveRegion: true,
      label:
          '$successHeadline $fullName, ID $studentIdNumber, status $statusUpper',
      child: EntranceFader(
        duration: const Duration(milliseconds: 300),
        offset: const Offset(0.0, 8.0),
        child: Container(
          padding: EdgeInsets.all(d.lg),
          decoration: _cardDecoration(d),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const AnimatedCheckmark(size: 64),
                    SizedBox(height: d.sm),
                    Text(
                      successHeadline,
                      style: d.cardTitle.copyWith(color: d.success),
                      textAlign: TextAlign.center,
                      softWrap: true,
                    ),
                    SizedBox(height: d.md),
                    CircleAvatar(
                      radius: 40,
                      backgroundColor: d.selection,
                      backgroundImage: photoUrl != null && photoUrl.isNotEmpty
                          ? CachedNetworkImageProvider(photoUrl)
                          : null,
                      child: photoUrl == null || photoUrl.isEmpty
                          ? Text(
                              _resolveInitials(fullName),
                              style: d.sectionTitle.copyWith(
                                color: d.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            )
                          : null,
                    ),
                  ],
                ),
              ),
              SizedBox(height: d.md),
              Text(
                fullName,
                style: d.sectionTitle,
                textAlign: TextAlign.center,
                softWrap: true,
              ),
              SizedBox(height: d.xs),
              Text(
                'Student ID: $studentIdNumber',
                style: d.body.copyWith(fontWeight: FontWeight.w600),
                textAlign: TextAlign.center,
              ),
              if (academicParts.isNotEmpty) ...[
                SizedBox(height: d.xs),
                Text(
                  academicParts,
                  style: d.supporting,
                  textAlign: TextAlign.center,
                  softWrap: true,
                ),
              ],
              SizedBox(height: d.md),
              Center(
                child: StatusBadge(
                  status: rawStatus,
                  label: isCheckOut
                      ? 'CHECK-OUT RECORDED ($statusUpper)'
                      : 'CHECK-IN: $statusUpper',
                ),
              ),
              SizedBox(height: d.md),
              Container(
                padding: EdgeInsets.all(d.gap),
                decoration: BoxDecoration(
                  color: d.isDark ? d.muted : const Color(0xFFFBFBFA),
                  borderRadius: BorderRadius.circular(d.radiusControl),
                  border: Border.all(
                    color: d.isDark
                        ? d.border
                        : d.authDark.withValues(alpha: 0.08),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$timeLabel: $primaryTimestamp',
                      style: d.supporting.copyWith(
                        color: d.foreground,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (isCheckOut && checkInTime.isNotEmpty) ...[
                      SizedBox(height: d.xs),
                      Text(
                        'Check-In Time: $checkInTime',
                        style: d.supporting,
                      ),
                    ],
                  ],
                ),
              ),
              SizedBox(height: d.lg),
              AppButton(
                key: const ValueKey<String>('scan-next-button'),
                label: 'Scan Next QR Code',
                pill: true,
                icon: LucideIcons.scanLine,
                onPressed: onScanNext,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
