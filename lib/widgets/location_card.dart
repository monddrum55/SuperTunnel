import 'package:material_ui/material_ui.dart';

import '../services/api_service.dart';
import '../theme/app_theme.dart';

class CountryFlag extends StatelessWidget {
  final String code;

  const CountryFlag({super.key, required this.code});

  @override
  Widget build(BuildContext context) {
    Widget flag;

    switch (code.toLowerCase()) {
      case 'fr':
        flag = const Row(
          children: [
            Expanded(
              child: ColoredBox(
                color: Color(0xFF002395),
                child: SizedBox.expand(),
              ),
            ),
            Expanded(
              child: ColoredBox(color: Colors.white, child: SizedBox.expand()),
            ),
            Expanded(
              child: ColoredBox(
                color: Color(0xFFED2939),
                child: SizedBox.expand(),
              ),
            ),
          ],
        );

        break;

      case 'jp':
        flag = Center(
          child: Container(
            width: 14,
            height: 14,
            decoration: const BoxDecoration(
              color: Color(0xFFBC002D),
              shape: BoxShape.circle,
            ),
          ),
        );

        break;

      default:
        flag = ColoredBox(
          color: AppColors.surfaceLight,
          child: Center(
            child: Text(
              code.toUpperCase(),
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(5),
      child: SizedBox(
        width: 36,
        height: 25,
        child: ColoredBox(color: Colors.white, child: flag),
      ),
    );
  }
}

class LocationCard extends StatelessWidget {
  final VpnLocation? location;
  final bool connected;
  final bool enabled;
  final VoidCallback onTap;

  const LocationCard({
    super.key,
    required this.location,
    required this.connected,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final serverId = location?.id ?? '';

    final code = serverId.length >= 2 ? serverId.substring(0, 2) : '--';

    return Material(
      color: AppColors.surface,

      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(19),
        side: const BorderSide(color: AppColors.border),
      ),

      child: InkWell(
        onTap: enabled ? onTap : null,

        borderRadius: BorderRadius.circular(19),

        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 16),

          child: Row(
            children: [
              CountryFlag(code: code),

              const SizedBox(width: 14),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,

                  children: [
                    Text(
                      location?.country ?? 'Select location',

                      overflow: TextOverflow.ellipsis,

                      style: const TextStyle(
                        color: AppColors.text,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),

                    const SizedBox(height: 4),

                    Text(
                      '${serverId.toUpperCase()}  •  IKEv2',

                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),

              Icon(
                connected
                    ? Icons.lock_outline_rounded
                    : Icons.keyboard_arrow_down_rounded,

                color: connected
                    ? AppColors.connected
                    : AppColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
