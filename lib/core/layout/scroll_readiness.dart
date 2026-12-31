import 'package:flutter/widgets.dart';

/// An attached position may not yet have laid out its scroll extents. In
/// particular, jumpTo starts a ballistic simulation which reads those extents.
/// Home also reads offset/position, which require exactly one attached client.
bool scrollControllerIsReady(ScrollController controller) =>
    controller.positions.length == 1 &&
    controller.position.hasPixels &&
    controller.position.hasViewportDimension &&
    controller.position.hasContentDimensions;
