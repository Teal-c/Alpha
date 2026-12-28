/// The place [step] away from [index] in a list whose ends meet.
///
/// A page stops at the end first, and so does an arrow kept down: in a long
/// list, only a new press goes around.
int around(int index, int step, int length, {bool held = false}) {
  if (length == 0) return 0;
  // The list may have become shorter meanwhile.
  final from = index < length ? index : length - 1;
  final next = from + step;
  if (next >= 0 && next < length) return next;
  final (end, other) = step < 0 ? (0, length - 1) : (length - 1, 0);
  return held || from != end ? end : other;
}
