import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/orange_theme.dart';

class KineticInput extends StatefulWidget {
  final String label;
  final String? hintText;
  final String? placeholder;
  final TextEditingController? controller;
  final TextInputType keyboardType;
  final bool obscureText;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;

  /// Shown under the field in the error colour while it is not null.
  final String? errorText;

  /// For example [AutofillHints.email] or [AutofillHints.newPassword]. Wrap the
  /// form in an [AutofillGroup] so the phone can offer saved values.
  final Iterable<String>? autofillHints;
  final TextInputAction? textInputAction;

  /// Called when the keyboard's action key (Next, Done) is pressed.
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;
  final ValueChanged<bool>? onFocusChange;
  final bool enabled;
  final int? maxLines;
  final int? minLines;
  final List<TextInputFormatter>? inputFormatters;

  const KineticInput({
    super.key,
    this.label = "",
    this.hintText,
    this.placeholder,
    this.controller,
    this.keyboardType = TextInputType.text,
    this.obscureText = false,
    this.validator,
    this.onChanged,
    this.errorText,
    this.autofillHints,
    this.textInputAction,
    this.onSubmitted,
    this.focusNode,
    this.onFocusChange,
    this.enabled = true,
    this.maxLines = 1,
    this.minLines,
    this.inputFormatters,
  });

  @override
  State<KineticInput> createState() => _KineticInputState();
}

class _KineticInputState extends State<KineticInput> {
  FocusNode? _ownedFocusNode;
  FocusNode get _focusNode =>
      widget.focusNode ?? (_ownedFocusNode ??= FocusNode());
  bool _isFocused = false;
  late bool _obscured = widget.obscureText;

  void _handleFocus() {
    final hasFocus = _focusNode.hasFocus;
    setState(() {
      _isFocused = hasFocus;
    });
    widget.onFocusChange?.call(hasFocus);
  }

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_handleFocus);
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocus);
    _ownedFocusNode?.dispose();
    super.dispose();
  }

  bool get _isEmail => widget.keyboardType == TextInputType.emailAddress;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.label.isNotEmpty) ...[
          // Read as the name of the field below (see the Semantics there), not
          // as a separate line.
          ExcludeSemantics(
            child: Text(
              widget.label,
              style: OrangeTypography.cardSubtitle.copyWith(
                color: _isFocused
                    ? OrangeColors.accent
                    : OrangeColors.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
        Semantics(
          label: widget.label.isEmpty ? null : widget.label,
          child: TextFormField(
            controller: widget.controller,
            focusNode: _focusNode,
            enabled: widget.enabled,
            keyboardType: widget.keyboardType,
            obscureText: _obscured,
            maxLines: widget.obscureText ? 1 : widget.maxLines,
            minLines: widget.obscureText ? null : widget.minLines,
            inputFormatters: widget.inputFormatters,
            validator: widget.validator,
            onChanged: widget.onChanged,
            autofillHints: widget.autofillHints,
            textInputAction: widget.textInputAction,
            onFieldSubmitted: widget.onSubmitted,
            // Passwords and email addresses are not words to correct or learn.
            autocorrect: !widget.obscureText && !_isEmail,
            enableSuggestions: !widget.obscureText,
            style: OrangeTypography.body,
            decoration: InputDecoration(
              hintText: widget.placeholder ?? widget.hintText,
              // A live region, so a screen reader says the message when it
              // appears instead of leaving the user to find it.
              error: widget.errorText == null
                  ? null
                  : Semantics(
                      liveRegion: true,
                      child: Text(
                        widget.errorText!,
                        style: Theme.of(
                          context,
                        ).inputDecorationTheme.errorStyle,
                      ),
                    ),
              suffixIcon: widget.obscureText
                  ? IconButton(
                      icon: Icon(
                        _obscured
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        color: OrangeColors.textSecondary,
                      ),
                      tooltip: _obscured ? 'Show password' : 'Hide password',
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      onPressed: () => setState(() => _obscured = !_obscured),
                    )
                  : null,
            ),
          ),
        ),
      ],
    );
  }
}
