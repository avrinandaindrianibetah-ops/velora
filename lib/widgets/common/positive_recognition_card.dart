import 'package:flutter/material.dart';
import '../../core/theme/app_typography.dart';
import '../../services/positive_recognition_service.dart';
import 'velora_3d_icon.dart';

/// Kartu Apresiasi & Lencana Kedisiplinan Positif Siswa (Enterprise Clean, tanpa gimik).
class PositiveRecognitionCard extends StatelessWidget {
  final StudentRecognitionProfile profile;

  const PositiveRecognitionCard({
    super.key,
    required this.profile,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Velora3DIconBadge(
                icon: Icons.workspace_premium_rounded,
                tone: Velora3DIconTone.success,
                size: Velora3DIconSize.medium,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Apresiasi Kedisiplinan (${profile.earnedCount}/${profile.badges.length} Lencana)',
                      style: AppTypography.cardTitle(
                        fontSize: 14,
                        color: AppTypography.inkHeading,
                      ),
                    ),
                    Text(
                      'Hadir tepat waktu: ${profile.currentOnTimeStreakDays} hari beruntun',
                      style: AppTypography.supporting(
                        fontSize: 12,
                        color: AppTypography.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: profile.badges.map((b) {
              return Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: b.earned
                      ? const Color(0xFFF0FDF4)
                      : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: b.earned
                        ? const Color(0xFF86EFAC)
                        : const Color(0xFFE2E8F0),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      b.earned
                          ? Icons.verified_rounded
                          : Icons.lock_outline_rounded,
                      size: 15,
                      color: b.earned
                          ? const Color(0xFF059669)
                          : const Color(0xFF94A3B8),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      b.title,
                      style: AppTypography.subtitle(
                        fontSize: 12,
                        color: b.earned
                            ? const Color(0xFF065F46)
                            : AppTypography.inkMuted,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}
