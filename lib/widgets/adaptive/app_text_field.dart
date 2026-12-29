// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/apple_look.dart';

/// A text field in the look of the platform. Every text field of the app is
/// one: a Material field with its floating label on Android, on iPhone an
/// iOS field with the label above it. What stands under the field is the
/// same on both: [error], or else [helper], and the count for a [maxLength].
class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    required this.controller,
    this.label,
    this.hint,
    this.helper,
    this.error,
    this.suffix,
    this.boxed = false,
    this.autofocus = false,
    this.autocorrect = true,
    this.enableSuggestions = true,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.textInputAction,
    this.inputFormatters,
    this.minLines,
    this.maxLines = 1,
    this.maxLength,
    this.expands = false,
    this.onChanged,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String? label;

  /// Shown in the field while it is empty.
  final String? hint;
  final String? helper;
  final String? error;

  /// A unit after the text.
  final String? suffix;

  /// For a field on a page, not in a dialog. On Android it has a box around
  /// it then, in place of the line under it; an iPhone field always has its
  /// box.
  ///
  /// A tap beside it closes the keyboard (issue #160). Not in a dialog: that
  /// moves once the keyboard goes, and its buttons with it.
  final bool boxed;
  final bool autofocus;
  final bool autocorrect;
  final bool enableSuggestions;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;
  final int? minLines;
  final int? maxLines;
  final int? maxLength;

  /// As high as the room it has, the text starting at the top. [maxLines]
  /// means nothing then.
  final bool expands;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  /// How many lines of [hint], [helper] or [error] show.
  static const int _noteLines = 3;

  /// For a tap beside a field on a page. Another text field, and the menu
  /// over a selection, are not "beside".
  void Function(PointerEvent)? get _closeKeyboard =>
      boxed ? (_) => FocusManager.instance.primaryFocus?.unfocus() : null;

  @override
  Widget build(BuildContext context) =>
      context.appleLook ? _apple(context) : _material();

  Widget _material() => TextField(
        controller: controller,
        autofocus: autofocus,
        autocorrect: autocorrect,
        enableSuggestions: enableSuggestions,
        keyboardType: keyboardType,
        textCapitalization: textCapitalization,
        textInputAction: textInputAction,
        inputFormatters: inputFormatters,
        minLines: minLines,
        maxLines: expands ? null : maxLines,
        maxLength: maxLength,
        expands: expands,
        textAlignVertical: expands ? TextAlignVertical.top : null,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          hintMaxLines: _noteLines,
          helperText: helper,
          helperMaxLines: _noteLines,
          errorText: error,
          errorMaxLines: _noteLines,
          suffixText: suffix,
          border: boxed ? const OutlineInputBorder() : null,
        ),
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        // Once the finger is lifted, not as it comes down: a back swipe
        // begins with a touch too, until Android takes it over. It closes the
        // keyboard by itself, and with that gone it would leave the page.
        onTapUpOutside: _closeKeyboard,
      );

  Widget _apple(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final small = theme.textTheme.bodySmall!
        .copyWith(color: scheme.onSurfaceVariant, letterSpacing: 0);
    final body = theme.textTheme.bodyLarge!.copyWith(letterSpacing: 0);
    final label = this.label;
    final suffix = this.suffix;
    final error = this.error;
    final note = error ?? helper;
    final max = maxLength;

    final field = Semantics(
      label: label,
      child: CupertinoTextField(
        controller: controller,
        placeholder: hint,
        placeholderStyle: body.copyWith(color: scheme.onSurfaceVariant),
        style: body.copyWith(color: scheme.onSurface),
        cursorColor: scheme.primary,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: scheme.surface,
          border: Border.all(
            color: error == null ? scheme.outline : scheme.error,
          ),
          borderRadius: BorderRadius.circular(10),
        ),
        suffix: suffix == null || suffix.isEmpty
            ? null
            : Padding(
                padding: const EdgeInsetsDirectional.only(end: 10),
                child: Text(suffix, style: body.merge(small)),
              ),
        autofocus: autofocus,
        autocorrect: autocorrect,
        enableSuggestions: enableSuggestions,
        keyboardType: keyboardType,
        textCapitalization: textCapitalization,
        textInputAction: textInputAction,
        inputFormatters: inputFormatters,
        minLines: minLines,
        maxLines: expands ? null : maxLines,
        maxLength: max,
        expands: expands,
        textAlignVertical: expands ? TextAlignVertical.top : null,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        // As the finger comes down: this field does nothing with
        // onTapUpOutside, and on iPhone no keyboard stands in the way of a
        // back swipe.
        onTapOutside: _closeKeyboard,
      ),
    );

    return Column(
      mainAxisSize: expands ? MainAxisSize.max : MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (label != null)
          Padding(
            padding: const EdgeInsets.only(left: 2, right: 2, bottom: 6),
            // Said with the field.
            child: ExcludeSemantics(
              child: Text(label, textAlign: TextAlign.start, style: small),
            ),
          ),
        if (expands) Expanded(child: field) else field,
        if (note != null || max != null)
          Padding(
            padding: const EdgeInsets.only(left: 2, right: 2, top: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: note == null
                      ? const SizedBox.shrink()
                      // Not part of the field to VoiceOver, which says an
                      // error when it comes up.
                      : Semantics(
                          container: true,
                          liveRegion: error != null,
                          child: Text(
                            note,
                            textAlign: TextAlign.start,
                            maxLines: _noteLines,
                            style: error == null
                                ? small
                                : small.copyWith(color: scheme.error),
                          ),
                        ),
                ),
                if (max != null) _Count(controller, max: max, style: small),
              ],
            ),
          ),
      ],
    );
  }
}

/// "12/1000" under a field, as a Material field shows it.
class _Count extends StatelessWidget {
  const _Count(this.controller, {required this.max, required this.style});

  final TextEditingController controller;
  final int max;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: controller,
        builder: (context, value, _) {
          final length = value.text.characters.length;
          return Text(
            '$length/$max',
            style: style,
            semanticsLabel: MaterialLocalizations.of(context)
                .remainingTextFieldCharacterCount(
              (max - length).clamp(0, max),
            ),
          );
        },
      );
}
