part of 'panorama_home.dart';

class _Sortable extends StatefulWidget {
  const _Sortable(
      {super.key,
      required this.index,
      required this.count,
      required this.active,
      required this.selected,
      required this.child});
  final int index, count;
  final bool active, selected;
  final Widget child;
  @override
  State<_Sortable> createState() => _SortableState();
}

class _SortableState extends State<_Sortable>
    with SingleTickerProviderStateMixin {
  late final AnimationController phase = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 330));
  @override
  void initState() {
    super.initState();
    if (widget.active) phase.repeat();
  }

  @override
  void didUpdateWidget(_Sortable old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) {
      if (widget.active) {
        phase.repeat();
      } else {
        phase.reset();
      }
    }
  }

  @override
  void dispose() {
    phase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget arrow(bool left) => Align(
        alignment: left ? Alignment.centerLeft : Alignment.centerRight,
        child: FractionallySizedBox(
            heightFactor: .34,
            child: FittedBox(
                child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 5),
                    decoration: const BoxDecoration(
                        color: Colors.amber, shape: BoxShape.circle),
                    child: Icon(left ? Icons.chevron_left : Icons.chevron_right,
                        color: Colors.black, size: 28)))));
    return AnimatedBuilder(
        animation: phase,
        child: Stack(fit: StackFit.expand, children: [
          RepaintBoundary(child: widget.child),
          if (widget.selected && widget.index > 0)
            IgnorePointer(child: arrow(true)),
          if (widget.selected && widget.index + 1 < widget.count)
            IgnorePointer(child: arrow(false))
        ]),
        builder: (_, child) => Transform.rotate(
            angle: widget.active
                ? math.sin(phase.value * math.pi * 2 + widget.index * 2.35) *
                    .014
                : 0,
            child: child));
  }
}
