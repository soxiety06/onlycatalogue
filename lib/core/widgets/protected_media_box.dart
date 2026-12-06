import 'package:material_ui/material_ui.dart';

class ProtectedMediaBox extends StatelessWidget {
  final Widget child;
  final String? watermarkText;

  const ProtectedMediaBox({super.key, required this.child, this.watermarkText});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      // Intercepts right-click / secondary click on Web & Desktop
      onSecondaryTapDown: (_) {},
      // Intercepts long-press image save prompts on iOS/Android
      onLongPress: () {},
      child: SelectionContainer.disabled(
        child: Stack(
          fit: StackFit.expand,
          children: [
            child,
            // Transparent shield absorbing direct browser image-drag attempts
            Positioned.fill(
              child: AbsorbPointer(
                absorbing: false,
                child: Container(color: Colors.transparent),
              ),
            ),
            if (watermarkText != null && watermarkText!.isNotEmpty)
              Positioned(
                bottom: 12,
                right: 14,
                child: IgnorePointer(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      watermarkText!,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.65),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
