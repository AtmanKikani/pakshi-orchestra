import 'package:material_ui/material_ui.dart';

import '../../data/catalog.dart';
import '../theme.dart';

/// The small round bird photo used across the app, ringed in its role colour.
class BirdAvatar extends StatelessWidget {
  final Species? species;
  final String? networkUrl;
  final double size;
  final Color ring;
  const BirdAvatar({super.key, this.species, this.networkUrl, this.size = 30, this.ring = Pk.faint});

  @override
  Widget build(BuildContext context) {
    final border = size >= 40 ? 2.0 : 1.6;
    Widget? img;
    if (species?.photoAsset != null) {
      img = Image.asset(species!.photoAsset!, fit: BoxFit.cover, cacheWidth: (size * 3).round());
    } else if (networkUrl != null) {
      img = Image.network(networkUrl!, fit: BoxFit.cover, errorBuilder: (_, _, _) => _fallback());
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Pk.avatar,
        border: Border.all(color: ring, width: border),
      ),
      child: ClipOval(child: img ?? _fallback()),
    );
  }

  Widget _fallback() => Center(
    child: Icon(Icons.flutter_dash, size: size * 0.55, color: Pk.muted),
  );
}

class RoleChip extends StatelessWidget {
  final String label;
  final Color color;
  final VoidCallback? onTap;
  final bool dropdown;
  const RoleChip({super.key, required this.label, required this.color, this.onTap, this.dropdown = false});

  @override
  Widget build(BuildContext context) {
    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(99)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Pk.bg),
          ),
          if (dropdown) const Icon(Icons.expand_more, size: 13, color: Pk.bg),
        ],
      ),
    );
    return onTap == null ? chip : InkWell(onTap: onTap, borderRadius: BorderRadius.circular(99), child: chip);
  }
}

/// Photo credit, shown wherever a bird photo is shown large.
class PhotoCredit extends StatelessWidget {
  final Species s;
  const PhotoCredit(this.s, {super.key});
  @override
  Widget build(BuildContext context) => s.photoCredit == null
      ? const SizedBox.shrink()
      : Text(
          'Photo ${s.photoCredit} · iNaturalist',
          style: const TextStyle(fontSize: 10, color: Pk.faint),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        );
}
