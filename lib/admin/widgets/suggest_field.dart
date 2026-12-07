import 'package:flutter/material.dart';
import '../../theme/app_colors.dart';

/// Text field that suggests matching values from [options] (e.g. the managed
/// category or brand names) while still allowing a new value.
class SuggestField extends StatefulWidget {
  final TextEditingController controller;
  final List<String> options;
  final String hintText;
  final IconData icon;
  final String? Function(String?)? validator;
  final TextCapitalization textCapitalization;

  const SuggestField({
    super.key,
    required this.controller,
    required this.options,
    required this.hintText,
    required this.icon,
    this.validator,
    this.textCapitalization = TextCapitalization.words,
  });

  @override
  State<SuggestField> createState() => _SuggestFieldState();
}

class _SuggestFieldState extends State<SuggestField> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RawAutocomplete<String>(
      textEditingController: widget.controller,
      focusNode: _focus,
      optionsBuilder: (value) {
        final q = value.text.trim().toLowerCase();
        final matches = widget.options.where((o) => q.isEmpty || o.toLowerCase().contains(q));
        // Hide the list when the text already equals an option exactly.
        if (matches.length == 1 && matches.first.toLowerCase() == q) return const [];
        return matches.take(8);
      },
      fieldViewBuilder: (context, controller, focusNode, onSubmit) => TextFormField(
        controller: controller,
        focusNode: focusNode,
        textCapitalization: widget.textCapitalization,
        validator: widget.validator,
        decoration: InputDecoration(
          hintText: widget.hintText,
          prefixIcon: Icon(widget.icon, color: AppColors.textSecondary, size: 18),
        ),
      ),
      optionsViewBuilder: (context, onSelected, options) => Align(
        alignment: Alignment.topLeft,
        child: Material(
          elevation: 6,
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 260, maxWidth: 380),
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 6),
              shrinkWrap: true,
              children: [
                for (final o in options)
                  InkWell(
                    onTap: () => onSelected(o),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      child: Text(o, style: const TextStyle(fontSize: 13)),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
