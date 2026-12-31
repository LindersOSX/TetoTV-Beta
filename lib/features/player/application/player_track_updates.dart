import 'dart:async';

import 'package:media_kit/media_kit.dart';

/// Both pickers refresh for selected-track events as well as discovery events.
/// Engines can select a default language without publishing a new track list.
/// Subscriptions belong only to the open picker and are cancelled together.
Stream<Tracks> playerTrackPickerUpdates({
  required Stream<Tracks> choices,
  required Stream<Track> selection,
  required Tracks Function() readChoices,
}) => Stream<Tracks>.multi((controller) {
  var remaining = 2;
  void done() {
    if (--remaining == 0) controller.closeSync();
  }

  void emit(Tracks tracks) {
    if (!controller.isClosed) controller.addSync(tracks);
  }

  final choiceSubscription = choices.listen(
    emit,
    onError: controller.addErrorSync,
    onDone: done,
  );
  final selectionSubscription = selection.listen(
    (_) => emit(readChoices()),
    onError: controller.addErrorSync,
    onDone: done,
  );
  controller.onCancel = () async {
    await Future.wait([
      choiceSubscription.cancel(),
      selectionSubscription.cancel(),
    ]);
  };
});
