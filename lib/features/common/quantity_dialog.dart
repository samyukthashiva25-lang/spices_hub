import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Server-enforced quantity bounds for a cart line.
const int kMinQuantity = 1;
const int kMaxQuantity = 10000;

/// Prompts for an exact quantity (1..10000). Returns null if cancelled.
Future<int?> showQuantityDialog(BuildContext context, {required int initial}) {
  return showDialog<int>(
    context: context,
    builder: (_) => _QuantityDialog(initial: initial),
  );
}

class _QuantityDialog extends StatefulWidget {
  final int initial;
  const _QuantityDialog({required this.initial});

  @override
  State<_QuantityDialog> createState() => _QuantityDialogState();
}

class _QuantityDialogState extends State<_QuantityDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initial.toString());
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_formKey.currentState?.validate() != true) return;
    Navigator.pop(context, int.parse(_controller.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Enter quantity'),
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(5)],
          decoration: const InputDecoration(helperText: 'Between $kMinQuantity and $kMaxQuantity'),
          validator: (value) {
            final qty = int.tryParse(value?.trim() ?? '');
            if (qty == null || qty < kMinQuantity || qty > kMaxQuantity) {
              return 'Enter a number from $kMinQuantity to $kMaxQuantity';
            }
            return null;
          },
          onFieldSubmitted: (_) => _submit(),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        TextButton(onPressed: _submit, child: const Text('Update')),
      ],
    );
  }
}
