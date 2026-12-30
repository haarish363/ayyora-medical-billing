import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class KpiTone {
  const KpiTone({
    required this.bg,
    required this.border,
    required this.iconBg,
    required this.fg,
  });

  final Color bg;
  final Color border;
  final Color iconBg;
  final Color fg;
}

const kpiMintTone = KpiTone(
  bg: Color(0xFFE9F9F5),
  border: Color(0xFFD0EFE9),
  iconBg: Color(0xFFD2F2EB),
  fg: Color(0xFF009688),
);
const kpiBlueTone = KpiTone(
  bg: Color(0xFFEDF5FF),
  border: Color(0xFFD6E6FB),
  iconBg: Color(0xFFD9E9FF),
  fg: Color(0xFF2563EB),
);
const kpiPurpleTone = KpiTone(
  bg: Color(0xFFF4F0FF),
  border: Color(0xFFE3DBFA),
  iconBg: Color(0xFFE6DDFB),
  fg: Color(0xFF7C3AED),
);
const kpiOrangeTone = KpiTone(
  bg: Color(0xFFFFF5EA),
  border: Color(0xFFFBE0C6),
  iconBg: Color(0xFFFDE6CF),
  fg: Color(0xFFF97316),
);
const kpiPinkTone = KpiTone(
  bg: Color(0xFFFFF0F6),
  border: Color(0xFFFAD4E5),
  iconBg: Color(0xFFFBDDEB),
  fg: Color(0xFFEC4899),
);
const kpiSkyTone = KpiTone(
  bg: Color(0xFFEDF8FF),
  border: Color(0xFFD3ECFB),
  iconBg: Color(0xFFD9F0FC),
  fg: Color(0xFF0284C7),
);

class KpiCard extends StatelessWidget {
  const KpiCard({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.tone,
    this.badge,
    this.compact = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final KpiTone tone;
  final String? badge;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final iconBox = compact ? 36.0 : 42.0;
    final badgeText = badge;
    return Container(
      padding: EdgeInsets.all(compact ? 13 : 18),
      decoration: BoxDecoration(
        color: tone.bg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: tone.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: iconBox,
            height: iconBox,
            decoration: BoxDecoration(
              color: tone.iconBg,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: tone.fg, size: compact ? 19 : 22),
          ),
          SizedBox(height: compact ? 10 : 14),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: Color(0xFF334155),
              height: 1.2,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                fontSize: compact ? 22 : 27,
                fontWeight: FontWeight.w800,
                color: AppColors.text,
                letterSpacing: -0.6,
                height: 1.12,
              ),
            ),
          ),
          if (badgeText != null && badgeText.isNotEmpty) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.75),
                    borderRadius: BorderRadius.circular(50),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.trending_up_rounded,
                          size: 13, color: tone.fg),
                      const SizedBox(width: 4),
                      Text(
                        badgeText,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: tone.fg,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
