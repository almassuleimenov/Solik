import 'package:material_ui/material_ui.dart';
import 'package:sistema/core/format.dart';
import 'package:sistema/core/widgets/system_widgets.dart';

/// Лист с одним текстовым полем. null — пользователь передумал.
Future<String?> editText(
  BuildContext context, {
  required String title,
  required String label,
  String initial = '',
}) => showSystemSheet<String>(
  context,
  title: title,
  builder: (_) => _EditForm(
    label: label,
    initial: initial,
    numeric: false,
    validate: (_) => null,
  ),
);

Future<double?> editNumber(
  BuildContext context, {
  required String title,
  required String label,
  required double initial,
  bool allowZero = false,
}) async {
  final text = await showSystemSheet<String>(
    context,
    title: title,
    builder: (_) => _EditForm(
      label: label,
      // formatNumber округлил бы курс 0,355 до десятых.
      initial: initial == initial.roundToDouble()
          ? formatNumber(initial)
          : '$initial'.replaceAll('.', ','),
      numeric: true,
      validate: (text) {
        final value = parseNumber(text);
        if (value == null) return 'Введи число';
        if (value < 0 || (value == 0 && !allowZero)) {
          return 'Число должно быть больше нуля';
        }
        return null;
      },
    ),
  );
  return text == null ? null : parseNumber(text);
}

class _EditForm extends StatefulWidget {
  const _EditForm({
    required this.label,
    required this.initial,
    required this.numeric,
    required this.validate,
  });

  final String label;
  final String initial;
  final bool numeric;
  final String? Function(String text) validate;

  @override
  State<_EditForm> createState() => _EditFormState();
}

class _EditFormState extends State<_EditForm> {
  late final _controller = TextEditingController(text: widget.initial)
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.initial.length,
    );
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final text = _controller.text.trim();
    final error = widget.validate(text);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.pop(context, text);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: _controller,
        autofocus: true,
        autocorrect: false,
        keyboardType: widget.numeric
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        decoration: InputDecoration(labelText: widget.label, errorText: _error),
        onSubmitted: (_) => _save(),
      ),
      const SizedBox(height: 20),
      SystemButton(label: 'Сохранить', onPressed: _save),
    ],
  );
}
