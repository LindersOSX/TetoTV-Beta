import 'package:flutter/foundation.dart';

/// Connects the catalog's selection to onboarding's single Continue action.
class SetupExtensionSelectionController extends ChangeNotifier {
  Object? _owner;
  Future<bool> Function()? _install;
  bool Function()? _focusCatalog;
  bool _requestPending = false;
  int selectedCount = 0;
  bool busy = false;
  String? status;

  void attach({
    required Object owner,
    required Future<bool> Function() install,
    required bool Function() focusCatalog,
  }) {
    _owner = owner;
    _install = install;
    _focusCatalog = focusCatalog;
    selectedCount = 0;
    busy = false;
    status = null;
  }

  void detach(Object owner) {
    if (!identical(_owner, owner)) return;
    _owner = null;
    _install = null;
    _focusCatalog = null;
  }

  void update({required int count, required bool installing, String? message}) {
    selectedCount = count;
    busy = installing;
    status = message;
    notifyListeners();
  }

  Future<bool> installSelected() async {
    if (busy || _requestPending) return false;
    if (selectedCount == 0) return true;
    final install = _install;
    if (install == null) return false;
    _requestPending = true;
    try {
      return await install();
    } finally {
      _requestPending = false;
    }
  }

  bool focusCatalog() => _focusCatalog?.call() ?? false;
}
