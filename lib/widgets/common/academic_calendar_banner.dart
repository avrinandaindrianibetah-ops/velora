import 'package:flutter/material.dart';
import '../../core/theme/app_typography.dart';
import '../../services/academic_calendar_service.dart';
import 'velora_3d_icon.dart';

/// Banner ringkas Kalender Akademik yang muncul otomatis apabila hari ini
/// merupakan Hari Libur Resmi, Masa Ujian, atau Agenda Sekolah SMA Negeri 2 Tondano.
class AcademicCalendarBanner extends StatelessWidget {
  final EdgeInsetsGeometry margin;

  const AcademicCalendarBanner({
    super.key,
    this.margin = const EdgeInsets.only(bottom: 14),
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<AcademicCalendarEvent>>(
      stream: AcademicCalendarService.streamEvents(),
      builder: (
        BuildContext context,
        AsyncSnapshot<List<AcademicCalendarEvent>> snap,
      ) {
        final List<AcademicCalendarEvent> events =
            snap.data ?? const <AcademicCalendarEvent>[];
        final AcademicCalendarEvent? today =
            AcademicCalendarService.findEventForDate(
          AcademicCalendarService.nowWita(),
          events,
          alreadyWita: true,
        );
        if (today == null) return const SizedBox.shrink();

        final bool isHoliday = today.isHoliday;
        final Color bg =
            isHoliday ? const Color(0xFFFEF2F2) : const Color(0xFFEFF6FF);
        final Color border = isHoliday
            ? const Color(0xFFFCA5A5)
            : const Color(0xFFBFDBFE);
        final Color titleColor =
            isHoliday ? const Color(0xFF991B1B) : const Color(0xFF1E3A8A);

        return Container(
          margin: margin,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: border),
          ),
          child: Row(
            children: [
              Velora3DIconBadge(
                icon: isHoliday
                    ? Icons.event_busy_rounded
                    : Icons.event_available_rounded,
                tone: isHoliday
                    ? Velora3DIconTone.danger
                    : Velora3DIconTone.info,
                size: Velora3DIconSize.medium,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isHoliday
                          ? 'Hari Libur Resmi: ${today.title}'
                          : '${today.category.label}: ${today.title}',
                      style: AppTypography.cardTitle(
                        fontSize: 13.5,
                        color: titleColor,
                      ),
                    ),
                    if (today.notes.isNotEmpty)
                      Text(
                        today.notes,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.supporting(
                          fontSize: 12,
                          color: AppTypography.inkSecondary,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
