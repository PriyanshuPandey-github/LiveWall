import 'package:flutter/material.dart';

Future<String?> askText(
  BuildContext context,
  String title, {
  String initial = '',
  String hint = '',
}) async {
  final c = TextEditingController(text: initial);
  final value = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        maxLines: 3,
        decoration: InputDecoration(hintText: hint),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, c.text.trim()),
          child: const Text('Done'),
        ),
      ],
    ),
  );
  // Dialog route animations can still read its controller after pop.
  Future<void>.delayed(const Duration(seconds: 1), c.dispose);
  return value;
}

void notice(BuildContext context, Object message) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message.toString()),
      behavior: SnackBarBehavior.floating,
    ),
  );
}

Future<void> guarded(BuildContext context, Future<void> Function() work) async {
  try {
    await work();
  } catch (e) {
    if (context.mounted) {
      notice(context, e.toString().replaceFirst('Exception: ', ''));
    }
  }
}

class LiveSlider extends StatelessWidget {
  final String title;
  final double value, min, max;
  final ValueChanged<double> onChanged;
  const LiveSlider(
    this.title,
    this.value,
    this.onChanged, {
    super.key,
    this.min = 0,
    this.max = 1,
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        SizedBox(
          width: 94,
          child: Text(
            title,
            style: const TextStyle(fontSize: 12, color: Color(0xffb6b9c9)),
          ),
        ),
        Expanded(
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ),
        SizedBox(
          width: 42,
          child: Text(
            value.toStringAsFixed(2),
            style: const TextStyle(fontSize: 11),
          ),
        ),
      ],
    ),
  );
}

class Choice<T> extends StatelessWidget {
  final String title;
  final T value;
  final List<T> values;
  final String Function(T) text;
  final ValueChanged<T> onChanged;
  const Choice({
    super.key,
    required this.title,
    required this.value,
    required this.values,
    required this.text,
    required this.onChanged,
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: DropdownButtonFormField<T>(
      key: ValueKey<Object>((title, value)),
      isExpanded: true,
      initialValue: values.contains(value) ? value : null,
      decoration: InputDecoration(labelText: title),
      items: values
          .map(
            (v) => DropdownMenuItem(
              value: v,
              child: Text(text(v), overflow: TextOverflow.ellipsis),
            ),
          )
          .toList(),
      onChanged: (v) {
        if (v != null) onChanged(v);
      },
    ),
  );
}

const swatches = [
  0xffc1ff72,
  0xffb3a0ff,
  0xfff4edff,
  0xffed5a62,
  0xffffc85b,
  0xff65d6ff,
  0xff161827,
  0xff080a14,
];
Widget colorPicker(int selected, ValueChanged<int> onChanged) => Wrap(
  spacing: 8,
  runSpacing: 8,
  children: swatches
      .map(
        (color) => InkWell(
          onTap: () => onChanged(color),
          child: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: Color(color),
              shape: BoxShape.circle,
              border: Border.all(
                color: selected == color ? Colors.white : Colors.transparent,
                width: 2,
              ),
            ),
          ),
        ),
      )
      .toList(),
);
