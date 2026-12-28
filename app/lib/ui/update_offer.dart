import '../core/update/updater.dart';

/// Shows a new version by itself: nobody looks for it in the menu. Once for
/// each version, until Alpha is opened again, and only when [mayShow] agrees.
class UpdateOffer {
  UpdateOffer(this.updater, {required this.mayShow, required this.show}) {
    updater?.addListener(look);
  }

  /// Kept from one profile to the next.
  static int? _shown;

  final Updater? updater;
  final bool Function() mayShow;
  final void Function() show;

  void look() {
    final release = updater?.release;
    if (release == null ||
        updater?.status != UpdateStatus.available ||
        release.build == _shown ||
        !mayShow()) {
      return;
    }
    _shown = release.build;
    show();
  }

  /// A box keeps Alpha open for days: coming back to it counts as opening it.
  void startAgain() {
    _shown = null;
    updater?.check();
  }

  void dispose() => updater?.removeListener(look);
}
