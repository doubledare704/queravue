import '../../transfer/domain/transfer_models.dart';

class SchedulePreset {
  const SchedulePreset(this.label, this.expression);

  final String label;
  final String expression;
}

const schedulePresets = [
  SchedulePreset('Nightly at 02:00', '0 2 * * *'),
  SchedulePreset('Hourly', '0 * * * *'),
  SchedulePreset('Weekdays at 09:00', '0 9 * * 1-5'),
];

const commonTimeZones = [
  'UTC',
  'Europe/Kyiv',
  'Europe/London',
  'Europe/Berlin',
  'America/New_York',
  'America/Chicago',
  'America/Los_Angeles',
  'Asia/Tokyo',
  'Australia/Sydney',
  'Australia/Lord_Howe',
];

String formatUtcOffset(int seconds) {
  final sign = seconds < 0 ? '-' : '+';
  final abs = seconds.abs();
  final hours = (abs ~/ 3600).toString().padLeft(2, '0');
  final minutes = ((abs % 3600) ~/ 60).toString().padLeft(2, '0');
  return 'UTC$sign$hours:$minutes';
}

String previewFileName({
  required String template,
  required String jobName,
  required TransferFormat format,
  required DateTime now,
}) {
  String two(int v) => v.toString().padLeft(2, '0');
  final date = '${now.year}-${two(now.month)}-${two(now.day)}';
  final datetime = '$date-${two(now.hour)}${two(now.minute)}';
  return template
      .replaceAll('{job}', jobName.trim().isEmpty ? 'job' : jobName.trim())
      .replaceAll('{datetime}', datetime)
      .replaceAll('{date}', date)
      .replaceAll('{run}', '1')
      .replaceAll('{ext}', format.extension);
}

String describeTimeout(int seconds) {
  if (seconds % 3600 == 0) return '${seconds ~/ 3600} h';
  if (seconds % 60 == 0) return '${seconds ~/ 60} min';
  return '$seconds s';
}
