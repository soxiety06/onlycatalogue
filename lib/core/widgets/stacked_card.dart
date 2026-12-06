import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

class StackedCard extends StatefulWidget {
  final Widget? child;
  final Widget? secondaryChild;
  final String? label;
  final String? sublabel;
  final String? badgeText;
  final VoidCallback? onTap;
  final double aspectRatio;
  final bool isHero;

  const StackedCard({
    super.key,
    this.child,
    this.secondaryChild,
    this.label,
    this.sublabel,
    this.badgeText,
    this.onTap,
    this.aspectRatio = 3 / 4,
    this.isHero = false,
  });

  @override
  State<StackedCard> createState() => _StackedCardState();
}

class _StackedCardState extends State<StackedCard> {
  bool _isHovered = false;

  void _setHovered(bool value) {
    if (_isHovered == value) return;
    setState(() => _isHovered = value);
  }

  @override
  Widget build(BuildContext context) {
    final radius = widget.isHero ? 24.0 : 18.0;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => _setHovered(true),
      onExit: (_) => _setHovered(false),
      child: GestureDetector(
        onTap: widget.onTap,
        onLongPressStart: (_) => _setHovered(true),
        onLongPressEnd: (_) => _setHovered(false),
        child: AnimatedScale(
          scale: _isHovered ? 1.03 : 1.0,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          child: AspectRatio(
            aspectRatio: widget.aspectRatio,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Back offset card layer
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOutCubic,
                  top: _isHovered ? 12 : 7,
                  left: _isHovered ? 14 : 7,
                  right: _isHovered ? -14 : -7,
                  bottom: _isHovered ? 4 : 7,
                  child: AnimatedRotation(
                    turns: _isHovered ? 0.008 : 0.0,
                    duration: const Duration(milliseconds: 280),
                    curve: Curves.easeOutCubic,
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceElevated,
                        borderRadius: BorderRadius.circular(radius),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.08),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.45),
                            blurRadius: 18,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // Front full-bleed media card
                AnimatedContainer(
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  width: double.infinity,
                  height: double.infinity,
                  decoration: BoxDecoration(
                    color: AppTheme.cardFill,
                    borderRadius: BorderRadius.circular(radius),
                    border: Border.all(
                      color: _isHovered || widget.isHero
                          ? AppTheme.accentRose.withValues(alpha: 0.55)
                          : Colors.white.withValues(alpha: 0.10),
                      width: widget.isHero ? 1.5 : 1.0,
                    ),
                    boxShadow: _isHovered || widget.isHero
                        ? AppTheme.elevatedCardShadow
                        : [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.45),
                              blurRadius: 20,
                              offset: const Offset(0, 10),
                            ),
                          ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Primary front image
                      widget.child ?? const SizedBox.shrink(),

                      // Secondary back image revealed smoothly on hover
                      if (widget.secondaryChild != null)
                        AnimatedOpacity(
                          opacity: _isHovered ? 1.0 : 0.0,
                          duration: const Duration(milliseconds: 280),
                          curve: Curves.easeInOut,
                          child: widget.secondaryChild!,
                        ),

                      // Deep bottom gradient scrim for legible overlay text
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        height: widget.isHero ? 120 : 96,
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.transparent,
                                  Colors.black.withValues(alpha: 0.55),
                                  Colors.black.withValues(alpha: 0.90),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),

                      // Optional top pill badge (e.g., MODEL OF THE WEEK)
                      if (widget.badgeText != null)
                        Positioned(
                          top: 12,
                          left: 12,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.72),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: AppTheme.accentGold.withValues(
                                  alpha: 0.65,
                                ),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.star_rounded,
                                  color: AppTheme.accentGold,
                                  size: 14,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  widget.badgeText!,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.6,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                      // Subtle hover preview indicator on top-right
                      if (widget.secondaryChild != null)
                        Positioned(
                          top: 12,
                          right: 12,
                          child: AnimatedOpacity(
                            opacity: _isHovered ? 1.0 : 0.75,
                            duration: const Duration(milliseconds: 200),
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.65),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.2),
                                ),
                              ),
                              child: Icon(
                                _isHovered
                                    ? Icons.flip_to_back_rounded
                                    : Icons.collections_outlined,
                                size: 14,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),

                      // Full-bleed bottom metadata overlay
                      if (widget.label != null || widget.sublabel != null)
                        Positioned(
                          left: 14,
                          right: 14,
                          bottom: 14,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (widget.label != null)
                                Text(
                                  widget.label!,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: widget.isHero ? 20 : 15,
                                    color: Colors.white,
                                    letterSpacing: -0.2,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              if (widget.sublabel != null) ...[
                                const SizedBox(height: 4),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    widget.sublabel!,
                                    style: TextStyle(
                                      fontSize: widget.isHero ? 12 : 11,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white.withValues(
                                        alpha: 0.9,
                                      ),
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
