import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:sistema/core/format.dart';
import 'package:sistema/core/theme/system_theme.dart';
import 'package:sistema/core/time/day.dart';
import 'package:sistema/core/widgets/system_widgets.dart';

/// Строка с временем: открывает системный барабан iOS.
class TimeRow extends StatelessWidget {
  const TimeRow({
    required this.title,
    required this.minutes,
    required this.onChanged,
    this.subtitle,
    super.key,
  });

  final String title;
  final String? subtitle;
  final int minutes;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => SystemRow(
    title: title,
    subtitle: subtitle,
    value: formatMinutes(minutes),
    onTap: () async {
      final picked = await _pick(
        context,
        title: title,
        mode: CupertinoDatePickerMode.time,
        initial: DateTime(2026, 1, 1, minutes ~/ 60, minutes % 60),
      );
      if (picked != null) onChanged(picked.hour * 60 + picked.minute);
    },
  );
}

class DateRow extends StatelessWidget {
  const DateRow({
    required this.title,
    required this.day,
    required this.onChanged,
    this.first,
    this.last,
    super.key,
  });

  final String title;
  final Day day;
  final Day? first;
  final Day? last;
  final ValueChanged<Day> onChanged;

  @override
  Widget build(BuildContext context) => SystemRow(
    title: title,
    value: '${formatDayShort(day)} ${day.year}',
    onTap: () async {
      final picked = await _pick(
        context,
        title: title,
        mode: CupertinoDatePickerMode.date,
        initial: day.at(0),
        minimum: first?.at(0),
        maximum: last?.at(0),
      );
      if (picked != null) onChanged(Day.fromDateTime(picked));
    },
  );
}

Future<DateTime?> _pick(
  BuildContext context, {
  required String title,
  required CupertinoDatePickerMode mode,
  required DateTime initial,
  DateTime? minimum,
  DateTime? maximum,
}) {
  var value = initial;
  return showSystemSheet<DateTime>(
    context,
    title: title,
    builder: (context) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 210,
          child: CupertinoTheme(
            data: CupertinoThemeData(
              brightness: Brightness.dark,
              textTheme: CupertinoTextThemeData(
                dateTimePickerTextStyle: SystemText.body.copyWith(fontSize: 21),
              ),
            ),
            child: CupertinoDatePicker(
              mode: mode,
              use24hFormat: true,
              initialDateTime: initial,
              minimumDate: minimum,
              maximumDate: maximum,
              onDateTimeChanged: (next) => value = next,
            ),
          ),
        ),
        const SizedBox(height: 16),
        SystemButton(
          label: 'Готово',
          onPressed: () => Navigator.pop(context, value),
        ),
      ],
    ),
  );
}
