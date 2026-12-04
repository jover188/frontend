import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import '../../core/animations/app_animations.dart';
import '../../core/constants/api_constants.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_page_scaffold.dart';
import '../../core/widgets/app_pressable.dart';
import '../../core/widgets/app_spinner.dart';
import '../../core/widgets/event_card.dart';
import '../../core/widgets/status_badge.dart';
import '../../models/event_model.dart';
import 'live_attendance_screen.dart';
import 'widgets/scan_result_content.dart';

class QrScannerScreen extends StatefulWidget {
  final EventModel event;
  final Map<String, dynamic>? initialScanResult;
  final String? initialScanError;
  final bool? cameraSupportedOverride;
  final bool initialIsProcessing;
  final String initialMode;
  @visibleForTesting
  final DateTime Function()? nowProvider;

  const QrScannerScreen({
    super.key,
    required this.event,
    this.initialScanResult,
    this.initialScanError,
    this.cameraSupportedOverride,
    this.initialIsProcessing = false,
    this.initialMode = 'auto',
    this.nowProvider,
  });

  @override
  State<QrScannerScreen> createState() => _QrScannerScreenState();
}

class _QrScannerScreenState extends State<QrScannerScreen> {
  static const String _beforeStartMessage =
      'Attendance scanning will open when the event starts.';
  static const String _endedMessage =
      'This event has ended. Attendance scanning is closed.';

  MobileScannerController? _scannerController;
  late EventModel _event;
  late String _mode;
  late bool _isProcessing;
  bool _isRefreshingEvent = false;
  Map<String, dynamic>? _activeScanResult;
  String? _activeScanMessage;
  String? _activeScanError;
  String? _activeDuplicateCode;
  Map<String, dynamic>? _activeDuplicateDetails;
  bool _isLocallyExpired = false;
  bool _wasBeforeStart = false;
  bool _blockedByServerBeforeStart = false;
  Timer? _expirationCheckTimer;

  DateTime _now() => (widget.nowProvider ?? DateTime.now)();

  bool get _isStatusActive {
    final statusNorm = _event.status.trim().toLowerCase();
    return statusNorm == 'published' || statusNorm == 'ongoing';
  }

  bool get _isEventEnded =>
      _isLocallyExpired || _event.hasEnded(now: _now());

  bool get _isEventBeforeStart =>
      _isStatusActive && !_isEventEnded && !_event.hasStarted(now: _now());

  bool get _isEventScannable =>
      _isStatusActive && !_isEventBeforeStart && !_isEventEnded;

  bool get _isCameraSupported =>
      widget.cameraSupportedOverride ??
      (defaultTargetPlatform != TargetPlatform.linux);

  bool get _hasScanFeedback =>
      _isProcessing ||
      _activeScanResult != null ||
      _activeDuplicateCode != null ||
      (_activeScanError != null && _activeScanError!.isNotEmpty);

  bool get _shouldMountCamera => _isEventScannable && _isCameraSupported;

  bool get _isScanningActive => _shouldMountCamera && !_hasScanFeedback;

  @override
  void initState() {
    super.initState();
    _event = widget.event;
    _mode = widget.initialMode;
    _isProcessing = widget.initialIsProcessing;
    _activeScanResult = widget.initialScanResult;
    _activeScanError = widget.initialScanError;

    _syncScheduleState(initial: true);
    _expirationCheckTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _syncScheduleState();
    });

    if (_shouldMountCamera) {
      _scannerController = MobileScannerController(autoStart: _isScanningActive);
    }
  }

  void _syncScheduleState({bool initial = false}) {
    final now = _now();
    final ended = _isLocallyExpired || _event.hasEnded(now: now);
    final beforeStart = _isStatusActive && !ended && !_event.hasStarted(now: now);
    final scannable = _isStatusActive && !beforeStart && !ended;

    if (ended) {
      _scannerController?.stop();
      if (initial) {
        _isLocallyExpired = true;
        _wasBeforeStart = false;
        _activeScanError ??= _endedMessage;
        return;
      }
      if (!_isLocallyExpired && mounted) {
        setState(() {
          _isLocallyExpired = true;
          _wasBeforeStart = false;
          _activeScanError = _endedMessage;
        });
      }
      return;
    }

    if (beforeStart) {
      _scannerController?.stop();
      if (initial) {
        _wasBeforeStart = true;
        return;
      }
      if (!_wasBeforeStart && mounted) {
        setState(() {
          _wasBeforeStart = true;
        });
      }
      return;
    }

    // Event is now active and scannable
    if (scannable &&
        !_blockedByServerBeforeStart &&
        (_wasBeforeStart ||
            (!_isLocallyExpired &&
                _scannerController == null &&
                _shouldMountCamera))) {
      if (initial) {
        _wasBeforeStart = false;
        return;
      }
      if (mounted) {
        setState(() {
          _wasBeforeStart = false;
          if (_activeScanError == _beforeStartMessage ||
              _activeScanError == _endedMessage) {
            _activeScanError = null;
          }
          if (_shouldMountCamera && _scannerController == null) {
            _scannerController =
                MobileScannerController(autoStart: _isScanningActive);
          }
        });
        if (_isScanningActive) {
          _scannerController?.start();
        }
      }
    }
  }

  Future<void> _refreshEventSchedule() async {
    if (_isRefreshingEvent) return;
    setState(() => _isRefreshingEvent = true);
    final response = await ApiClient().get(ApiConstants.eventDetail(_event.id));
    if (!mounted) return;
    setState(() {
      _isRefreshingEvent = false;
      if (response.success && response.data is Map) {
        _event = EventModel.fromJson(
          Map<String, dynamic>.from(response.data as Map),
        );
        if (_event.hasStarted(now: _now())) {
          _blockedByServerBeforeStart = false;
        }
        if (!_event.hasEnded(now: _now())) {
          _isLocallyExpired = false;
          if (_activeScanError == _endedMessage ||
              _activeScanError == _beforeStartMessage) {
            _activeScanError = null;
          }
        }
      }
    });
    _syncScheduleState();
    if (_shouldMountCamera && _scannerController == null && mounted) {
      setState(() {
        _scannerController =
            MobileScannerController(autoStart: _isScanningActive);
      });
    } else if (!_isScanningActive) {
      _scannerController?.stop();
    }
  }

  @override
  void didUpdateWidget(covariant QrScannerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.event != oldWidget.event) {
      _event = widget.event;
      if (!_event.hasEnded(now: _now())) {
        _isLocallyExpired = false;
      }
    }
    if (widget.initialMode != oldWidget.initialMode) {
      _mode = widget.initialMode;
    }
    if (widget.initialIsProcessing != oldWidget.initialIsProcessing) {
      _isProcessing = widget.initialIsProcessing;
    }
    if (widget.initialScanResult != oldWidget.initialScanResult) {
      _activeScanResult = widget.initialScanResult;
      _activeScanMessage = null;
    }
    if (widget.initialScanError != oldWidget.initialScanError) {
      _activeScanError = widget.initialScanError;
      _activeDuplicateCode = null;
      _activeDuplicateDetails = null;
    }
    _syncScheduleState();
    if (_shouldMountCamera && _scannerController == null) {
      _scannerController =
          MobileScannerController(autoStart: _isScanningActive);
    } else if (!_isScanningActive) {
      _scannerController?.stop();
    }
  }

  @override
  void dispose() {
    _expirationCheckTimer?.cancel();
    _scannerController?.dispose();
    super.dispose();
  }

  void _openAttendance() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => LiveAttendanceScreen(
          eventId: _event.id,
          eventTitle: _event.title,
          canCorrect: true,
        ),
      ),
    );
  }

  void _selectMode(String nextMode) {
    if (_isProcessing || _mode == nextMode) return;
    setState(() => _mode = nextMode);
  }

  void _clearScanFeedback() {
    if (_isProcessing || !_isEventScannable) return;
    setState(() {
      _activeScanResult = null;
      _activeScanMessage = null;
      _activeScanError = null;
      _activeDuplicateCode = null;
      _activeDuplicateDetails = null;
      _blockedByServerBeforeStart = false;
    });
    _scannerController?.start();
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_isProcessing ||
        _activeScanResult != null ||
        _activeDuplicateCode != null ||
        _activeScanError != null) {
      return;
    }

    final now = _now();
    if (_event.hasEnded(now: now) || _isLocallyExpired) {
      _scannerController?.stop();
      setState(() {
        _isLocallyExpired = true;
        _activeScanError = _endedMessage;
      });
      return;
    }

    if (!_isStatusActive || !_event.hasStarted(now: now)) {
      _scannerController?.stop();
      setState(() {
        _wasBeforeStart = _isStatusActive && !_event.hasStarted(now: now);
        _activeScanError = _isStatusActive
            ? _beforeStartMessage
            : "Attendance cannot be recorded for an event in '${_event.status}' status.";
      });
      return;
    }

    final List<Barcode> barcodes = capture.barcodes;
    if (barcodes.isEmpty) return;

    final String? rawValue = barcodes.first.rawValue?.trim();
    if (rawValue == null || rawValue.length != 64) {
      setState(() {
        _activeScanError =
            'Invalid QR code format. Expected a 64-character permanent student QR token.';
      });
      _scannerController?.stop();
      return;
    }

    setState(() {
      _isProcessing = true;
      _activeScanResult = null;
      _activeScanMessage = null;
      _activeScanError = null;
      _activeDuplicateCode = null;
      _activeDuplicateDetails = null;
    });
    _scannerController?.stop();

    final response = await ApiClient().post(
      ApiConstants.scanAttendance(_event.id),
      {
        'qr_token': rawValue,
        'mode': _mode,
      },
    );

    if (!mounted) return;

    final errorCode = response.rawBody?['error_code']?.toString();

    if (response.success && response.data is Map) {
      final resultMap = Map<String, dynamic>.from(response.data as Map);
      final serverMsg = response.message;
      if (serverMsg != null &&
          serverMsg.trim().isNotEmpty &&
          (resultMap['message'] == null ||
              resultMap['message'].toString().trim().isEmpty)) {
        resultMap['message'] = serverMsg;
      }
      setState(() {
        _isProcessing = false;
        _activeScanResult = resultMap;
        _activeScanMessage = serverMsg;
        _activeScanError = null;
        _activeDuplicateCode = null;
        _activeDuplicateDetails = null;
      });
      return;
    }

    if (!response.success) {
      if (errorCode == 'ERR_EVENT_NOT_STARTED') {
        _scannerController?.stop();
        setState(() {
          _isProcessing = false;
          _wasBeforeStart = true;
          _blockedByServerBeforeStart = true;
          _activeScanResult = null;
          _activeScanMessage = null;
          _activeDuplicateCode = null;
          _activeDuplicateDetails = null;
          _activeScanError = response.message ?? _beforeStartMessage;
        });
        _syncScheduleState();
        return;
      }

      if (errorCode == 'ERR_EVENT_NOT_ACTIVE') {
        final msg = (response.message ?? '').toLowerCase();
        final isEndedOrCompleted = msg.contains('ended') ||
            msg.contains('completed') ||
            _event.hasEnded(now: _now());
        if (isEndedOrCompleted) {
          _scannerController?.stop();
        }
        setState(() {
          _isProcessing = false;
          if (isEndedOrCompleted) {
            _isLocallyExpired = true;
            _wasBeforeStart = false;
          }
          _activeScanResult = null;
          _activeScanMessage = null;
          _activeDuplicateCode = null;
          _activeDuplicateDetails = null;
          _activeScanError = response.message ??
              (isEndedOrCompleted
                  ? _endedMessage
                  : 'Event is not active for attendance scanning.');
        });
        if (isEndedOrCompleted) {
          _syncScheduleState();
        }
        return;
      }

      if (errorCode == 'ERR_DUPLICATE_CHECK_IN' ||
          errorCode == 'ERR_ALREADY_CHECKED_OUT') {
        setState(() {
          _isProcessing = false;
          _activeScanResult = null;
          _activeScanMessage = null;
          _activeDuplicateCode = errorCode;
          _activeDuplicateDetails = response.data is Map
              ? Map<String, dynamic>.from(response.data as Map)
              : null;
          _activeScanError = response.message ??
              (errorCode == 'ERR_DUPLICATE_CHECK_IN'
                  ? 'Student has already checked in.'
                  : 'Student has already checked out.');
        });
        return;
      }

      setState(() {
        _isProcessing = false;
        _activeScanResult = null;
        _activeScanMessage = null;
        _activeDuplicateCode = null;
        _activeDuplicateDetails = null;
        _activeScanError = response.message ?? 'Attendance scan failed.';
      });
      return;
    }

    setState(() {
      _isProcessing = false;
      _activeScanResult = null;
      _activeScanMessage = null;
      _activeDuplicateCode = null;
      _activeDuplicateDetails = null;
      _activeScanError =
          response.message ?? 'Unexpected response received from server.';
    });
  }

  Widget _buildModeSelector(BuildContext context) {
    final d = context.design;
    return Container(
      padding: EdgeInsets.all(d.xs),
      decoration: BoxDecoration(
        color: d.card,
        borderRadius: BorderRadius.circular(d.radiusCard),
        border: Border.all(color: d.border),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stackModes = constraints.maxWidth < 460 ||
              MediaQuery.textScalerOf(context).scale(1) >= 1.5;
          final autoOption = _ModeToggleOption(
            key: const ValueKey<String>('scanner-mode-auto'),
            label: 'Auto (In / Out)',
            selected: _mode == 'auto',
            activeColor: d.primary,
            activeBg: d.selection,
            disabled: _isProcessing,
            onTap: () => _selectMode('auto'),
          );
          final checkInOption = _ModeToggleOption(
            key: const ValueKey<String>('scanner-mode-check-in'),
            label: 'Check-In Only',
            selected: _mode == 'check_in',
            activeColor: d.success,
            activeBg: d.successBackground,
            disabled: _isProcessing,
            onTap: () => _selectMode('check_in'),
          );
          final checkOutOption = _ModeToggleOption(
            key: const ValueKey<String>('scanner-mode-check-out'),
            label: 'Check-Out Only',
            selected: _mode == 'check_out',
            activeColor: d.information,
            activeBg: d.informationBackground,
            disabled: _isProcessing,
            onTap: () => _selectMode('check_out'),
          );

          if (stackModes) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                autoOption,
                SizedBox(height: d.xs),
                checkInOption,
                SizedBox(height: d.xs),
                checkOutOption,
              ],
            );
          }

          return Row(
            children: [
              Expanded(child: autoOption),
              SizedBox(width: d.xs),
              Expanded(child: checkInOption),
              SizedBox(width: d.xs),
              Expanded(child: checkOutOption),
            ],
          );
        },
      ),
    );
  }

  Widget _buildEventHeaderBanner(BuildContext context) {
    final d = context.design;
    return Container(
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
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: d.sm,
        runSpacing: d.sm,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _event.title,
                style: d.cardTitle,
              ),
              SizedBox(height: d.xs),
              Text(
                '${_event.venue} • ${_event.formattedEventDate} • ${EventCard.formatTimeRange(_event.startTime, _event.endTime)}',
                style: d.supporting,
              ),
            ],
          ),
          StatusBadge(
            status: _isEventEnded
                ? 'completed'
                : _isEventBeforeStart
                    ? 'pending'
                    : _event.status,
            label: _isEventEnded
                ? 'ENDED'
                : _isEventBeforeStart
                    ? 'NOT STARTED'
                    : null,
          ),
        ],
      ),
    );
  }

  Widget _buildNonActiveEventNotice(BuildContext context) {
    final d = context.design;
    final isEnded = _isEventEnded;
    final isBeforeStart = _isEventBeforeStart;

    return Container(
      padding: EdgeInsets.all(d.lg),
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
                  (isEnded || isBeforeStart)
                      ? LucideIcons.clock
                      : LucideIcons.lock,
                  color: d.warning,
                  size: 22,
                ),
              ),
              SizedBox(width: d.gap),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isEnded
                          ? 'Event Has Ended'
                          : isBeforeStart
                              ? 'Event Has Not Started'
                              : 'Scanning Not Active for This Event State',
                      style: d.cardTitle,
                    ),
                    SizedBox(height: d.xs),
                    StatusBadge(
                      status: isEnded
                          ? 'completed'
                          : isBeforeStart
                              ? 'pending'
                              : _event.status,
                      label: isEnded
                          ? 'ENDED'
                          : isBeforeStart
                              ? 'NOT STARTED'
                              : null,
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: d.md),
          Text(
            isEnded
                ? _endedMessage
                : isBeforeStart
                    ? _beforeStartMessage
                    : 'QR attendance scanning is only available when an event is published or ongoing. This event is currently ${_event.status.replaceAll('_', ' ')}.',
            style: d.body,
          ),
          SizedBox(height: d.lg),
          AppButton(
            key: const ValueKey<String>('scanner-view-attendance-button'),
            label: 'View attendance',
            pill: true,
            icon: LucideIcons.clipboardCheck,
            onPressed: _openAttendance,
          ),
        ],
      ),
    );
  }

  Widget _buildCameraUnsupportedNotice(BuildContext context) {
    final d = context.design;
    return Container(
      padding: EdgeInsets.all(d.lg),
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
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: EdgeInsets.all(d.sm),
                decoration: BoxDecoration(
                  color: d.informationBackground,
                  borderRadius: BorderRadius.circular(d.radiusControl),
                ),
                child: Icon(
                  LucideIcons.videoOff,
                  color: d.information,
                  size: 22,
                ),
              ),
              SizedBox(width: d.gap),
              Expanded(
                child: Text(
                  'Camera Scanner Unavailable on This Platform',
                  style: d.cardTitle,
                ),
              ),
            ],
          ),
          SizedBox(height: d.md),
          Text(
            'Live camera QR scanning is supported on Android, iOS, macOS, and web devices with camera access. You can still inspect and manage attendance records directly.',
            style: d.body,
          ),
          SizedBox(height: d.lg),
          AppButton(
            key: const ValueKey<String>('scanner-view-attendance-button'),
            label: 'View attendance',
            pill: true,
            icon: LucideIcons.clipboardCheck,
            onPressed: _openAttendance,
          ),
        ],
      ),
    );
  }

  Widget _buildCameraViewfinder(BuildContext context, {required double height}) {
    final d = context.design;
    return SizedBox(
      height: height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(d.radiusCard),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final target =
                (math.min(constraints.maxWidth, constraints.maxHeight) * 0.62)
                    .clamp(160.0, 280.0);
            final reticleSize = math.min(
              target,
              math.max(
                80.0,
                math.min(constraints.maxWidth, constraints.maxHeight) - 24.0,
              ),
            );

            final isCameraActive = _scannerController != null && _isScanningActive;

            return Stack(
              fit: StackFit.expand,
              children: [
                if (_scannerController != null)
                  MobileScanner(
                    controller: _scannerController!,
                    onDetect: _onDetect,
                  )
                else
                  const ColoredBox(color: Colors.black87),
                if (!isCameraActive && !_isProcessing)
                  Container(
                    color: Colors.black.withValues(alpha: 0.45),
                  ),
                Center(
                  child: Container(
                    key: const ValueKey<String>('scanner-reticle'),
                    width: reticleSize,
                    height: reticleSize,
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.white, width: 2.5),
                      borderRadius: BorderRadius.circular(d.radiusCard),
                    ),
                  ),
                ),
                if (isCameraActive)
                  Center(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(d.radiusCard),
                      child: AnimatedScannerLine(
                        width: reticleSize,
                        height: reticleSize,
                        color: d.brandCyan,
                      ),
                    ),
                  ),
                Positioned(
                  bottom: 12,
                  left: 12,
                  right: 12,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.15),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isCameraActive ? d.success : d.mutedForeground,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              isCameraActive
                                  ? 'Scanning Active • Align permanent student QR code'
                                  : _isProcessing
                                      ? 'Processing Scan…'
                                      : 'Scanner Paused • Tap Scan Next to resume',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: d.supporting.copyWith(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (_isProcessing)
                  Container(
                    color: Colors.black54,
                    alignment: Alignment.center,
                    child: const AppSpinner(color: Colors.white),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = context.design;
    final hasScanState = _isProcessing ||
        _activeScanResult != null ||
        _activeDuplicateCode != null ||
        (_activeScanError != null && _activeScanError!.isNotEmpty);

    final effectiveScanResult = _activeScanResult == null
        ? null
        : (_activeScanMessage != null &&
                _activeScanMessage!.trim().isNotEmpty &&
                (_activeScanResult!['message'] == null ||
                    _activeScanResult!['message'].toString().trim().isEmpty))
            ? <String, dynamic>{
                ..._activeScanResult!,
                'message': _activeScanMessage,
              }
            : _activeScanResult;

    final scanResultWidget = ScanResultContent(
      result: effectiveScanResult,
      errorMessage: _activeScanError,
      errorCode: _activeDuplicateCode,
      duplicateData: _activeDuplicateDetails,
      mode: _mode,
      isProcessing: _isProcessing,
      onScanNext: _clearScanFeedback,
      onOpenAttendance: _openAttendance,
    );

    return AppPageScaffold(
      title: 'QR Scanner — ${_event.title}',
      actions: [
        if (_shouldMountCamera && _scannerController != null) ...[
          IconButton(
            tooltip: 'Toggle Flash',
            icon: const Icon(LucideIcons.zap, size: 20),
            onPressed: () => _scannerController?.toggleTorch(),
          ),
          IconButton(
            tooltip: 'Switch Camera',
            icon: const Icon(LucideIcons.switchCamera, size: 20),
            onPressed: () => _scannerController?.switchCamera(),
          ),
        ],
        IconButton(
          key: const ValueKey<String>('scanner-refresh-button'),
          tooltip: 'Refresh Event Schedule',
          icon: const Icon(LucideIcons.refreshCw, size: 20),
          onPressed: _isRefreshingEvent ? null : _refreshEventSchedule,
        ),
        IconButton(
          tooltip: 'Attendance Records',
          icon: const Icon(LucideIcons.clipboardCheck, size: 20),
          onPressed: _openAttendance,
        ),
      ],
      body: !_isEventScannable
          ? SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildEventHeaderBanner(context),
                  SizedBox(height: d.md),
                  _buildNonActiveEventNotice(context),
                ],
              ),
            )
          : LayoutBuilder(
              builder: (context, constraints) {
                final wideLayout = constraints.maxWidth >= 900;
                final primaryStage = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildEventHeaderBanner(context),
                    SizedBox(height: d.gap),
                    _buildModeSelector(context),
                    SizedBox(height: d.gap),
                    if (_shouldMountCamera)
                      _buildCameraViewfinder(
                        context,
                        height: wideLayout ? 400 : 300,
                      )
                    else
                      _buildCameraUnsupportedNotice(context),
                  ],
                );

                if (wideLayout) {
                  return SingleChildScrollView(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: primaryStage),
                        SizedBox(width: d.lg),
                        SizedBox(
                          width: 360,
                          child: scanResultWidget,
                        ),
                      ],
                    ),
                  );
                }

                return SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      primaryStage,
                      if (hasScanState || _shouldMountCamera) ...[
                        SizedBox(height: d.md),
                        scanResultWidget,
                      ],
                    ],
                  ),
                );
              },
            ),
    );
  }
}

class _ModeToggleOption extends StatelessWidget {
  final String label;
  final bool selected;
  final Color activeColor;
  final Color activeBg;
  final bool disabled;
  final VoidCallback onTap;

  const _ModeToggleOption({
    super.key,
    required this.label,
    required this.selected,
    required this.activeColor,
    required this.activeBg,
    required this.disabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final d = context.design;
    return AppPressable(
      semanticLabel: label,
      selected: selected,
      onPressed: disabled ? null : onTap,
      child: Container(
        constraints: BoxConstraints(minHeight: d.minimumTarget),
        padding: EdgeInsets.symmetric(horizontal: d.md, vertical: d.sm),
        decoration: BoxDecoration(
          color: selected ? activeBg : Colors.transparent,
          borderRadius: BorderRadius.circular(d.radiusControl),
          border: Border.all(
            color: selected ? activeColor : Colors.transparent,
            width: 1.5,
          ),
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              selected
                  ? LucideIcons.circleDot
                  : LucideIcons.circle,
              size: 16,
              color: selected ? activeColor : d.mutedForeground,
            ),
            SizedBox(width: d.sm),
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                softWrap: true,
                style: d.body.copyWith(
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? activeColor : d.foreground,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
