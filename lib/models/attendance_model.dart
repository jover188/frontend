import 'user_model.dart';

class AttendanceModel {
  final int id;
  final String status;
  final String checkInTime;
  final String? checkOutTime;
  final bool autoCheckedOut;
  final StudentModel? student;

  AttendanceModel({
    required this.id,
    required this.status,
    required this.checkInTime,
    this.checkOutTime,
    this.autoCheckedOut = false,
    this.student,
  });

  factory AttendanceModel.fromJson(Map<String, dynamic> json) {
    return AttendanceModel(
      id: json['attendance_id'] ?? json['id'] ?? 0,
      status: json['status'] ?? 'present',
      checkInTime: json['check_in_time'] ?? '',
      checkOutTime: json['check_out_time'],
      autoCheckedOut:
          json['auto_checked_out'] == true || json['auto_checked_out'] == 1,
      student: json['student'] != null ? StudentModel.fromJson(json['student']) : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'status': status,
      'check_in_time': checkInTime,
      'check_out_time': checkOutTime,
      'auto_checked_out': autoCheckedOut,
      if (student != null)
        'student': {
          'id': student!.id,
          'student_id_number': student!.studentIdNumber,
          'full_name': student!.fullName,
          'course': student!.course,
          'year_level': student!.yearLevel,
          'section': student!.section,
          'department': student!.department,
          'contact_number': student!.contactNumber,
          'profile_photo_url': student!.profilePhotoUrl,
        },
    };
  }
}
