import 'package:material_ui/material_ui.dart';

class PasswordFields {
  PasswordFields({required this.onEdited});

  final VoidCallback onEdited;
  final password = TextEditingController();
  final confirm = TextEditingController();

  bool get matches => password.text == confirm.text;
  bool get filled => password.text.isNotEmpty;

  void clear() {
    password.clear();
    confirm.clear();
  }

  void dispose() {
    clear();
    password.dispose();
    confirm.dispose();
  }

  Widget build({bool autofocus = false}) => Column(
    children: [
      TextField(
        key: const Key('rbac-password'),
        controller: password,
        obscureText: true,
        autofocus: autofocus,
        enableSuggestions: false,
        autocorrect: false,
        decoration: const InputDecoration(labelText: 'Password'),
        onChanged: (_) => onEdited(),
      ),
      TextField(
        key: const Key('rbac-password-confirm'),
        controller: confirm,
        obscureText: true,
        enableSuggestions: false,
        autocorrect: false,
        decoration: InputDecoration(
          labelText: 'Confirm password',
          errorText: confirm.text.isNotEmpty && !matches
              ? 'Passwords do not match'
              : null,
        ),
        onChanged: (_) => onEdited(),
      ),
    ],
  );
}
