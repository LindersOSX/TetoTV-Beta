/// Fixed user-facing copy only. Native failures may contain signed media URLs,
/// private library addresses or HTTP headers and must not become UI text.
String playerFailureMessage(
  String nativeMessage, {
  bool canChooseStream = true,
}) {
  if (!canChooseStream) {
    return 'This video could not continue. Retry it or check Playback options.';
  }
  final message = nativeMessage.toLowerCase();
  if (RegExp(
    r'\b(401|403|410)\b|unauthori[sz]ed|forbidden|expired',
  ).hasMatch(message)) {
    return 'This stream is unavailable or its link has expired. Retry it or choose another stream.';
  }
  if (RegExp(r'codec|decoder|unsupported|video frames').hasMatch(message)) {
    return 'This video could not be decoded. Retry it, choose another stream, or check the decoder in Playback options.';
  }
  if (RegExp(
    r'network|socket|dns|host|timed? ?out|connection|http|tls',
  ).hasMatch(message)) {
    return 'Playback lost its connection. Check your network, then retry or choose another stream.';
  }
  return 'Playback could not continue. Retry this stream or choose another one.';
}
