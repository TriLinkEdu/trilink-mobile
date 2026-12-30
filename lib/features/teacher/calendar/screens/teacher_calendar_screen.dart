import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/services/connectivity_service.dart';
import '../../../../core/network/api_exceptions.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../core/widgets/shimmer_loading.dart';
import '../../../../core/database/app_database.dart';

class TeacherCalendarScreen extends StatefulWidget {
  const TeacherCalendarScreen({super.key});

  @override
  State<TeacherCalendarScreen> createState() => _TeacherCalendarScreenState();
}

class _TeacherCalendarScreenState extends State<TeacherCalendarScreen> {
  DateTime _currentMonth = DateTime.now();
  int _selectedDay = DateTime.now().day;

  bool _loading = true;
  String? _error;
  List<_CalendarEvent> _allEvents = [];

  List<int> get _daysWithEvents {
    final days = <int>{};
    for (final e in _allEvents) {
      if (e.date != null &&
          e.date!.year == _currentMonth.year &&
          e.date!.month == _currentMonth.month) {
        days.add(e.date!.day);
      }
    }
    return days.toList();
  }

  List<_CalendarEvent> get _eventsForSelectedDay {
    return _allEvents.where((e) {
      if (e.date == null) return false;
      return e.date!.year == _currentMonth.year &&
          e.date!.month == _currentMonth.month &&
          e.date!.day == _selectedDay;
    }).toList();
  }

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    // Get current month date range
    final firstDay = DateTime(_currentMonth.year, _currentMonth.month, 1);
    final lastDay = DateTime(_currentMonth.year, _currentMonth.month + 1, 0);
    final from =
        '${firstDay.year}-${firstDay.month.toString().padLeft(2, '0')}-${firstDay.day.toString().padLeft(2, '0')}';
    final to =
        '${lastDay.year}-${lastDay.month.toString().padLeft(2, '0')}-${lastDay.day.toString().padLeft(2, '0')}';

    // 1. Load from SQLite first
    try {
      final cached = await AppDatabase.instance.getCachedCalendarEvents(
        from: from,
        to: to,
      );
      if (cached.isNotEmpty && mounted) {
        setState(() {
          _allEvents = cached.map((e) => _CalendarEvent.fromJson(e)).toList();
          _loading = false;
        });
        final cachedAt = await AppDatabase.instance.calendarCachedAt();
        if (cachedAt != null && DateTime.now().difference(cachedAt).inHours < 6) {
          return;
        }
      }
    } catch (_) {}

    // 2. Fetch fresh from network
    try {
      final raw = await ApiService().getCalendarEvents(from: from, to: to);
      await AppDatabase.instance.upsertCalendarEvents(
        raw.cast<Map<String, dynamic>>(),
      );
      if (!mounted) return;
      setState(() {
        _allEvents = raw
            .map((e) => _CalendarEvent.fromJson(e as Map<String, dynamic>))
            .toList();
      });
    } catch (e) {
      if (_allEvents.isEmpty) setState(() => _error = userMessage(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _previousMonth() {
    setState(() {
      _currentMonth = DateTime(_currentMonth.year, _currentMonth.month - 1);
      _selectedDay = 1;
    });
  }

  void _nextMonth() {
    setState(() {
      _currentMonth = DateTime(_currentMonth.year, _currentMonth.month + 1);
      _selectedDay = 1;
    });
  }

  void _showAddEventDialog() {
    _showEventDialog();
  }

  void _showEventDialog({_CalendarEvent? existing}) {
    final isEdit = existing != null;
    final titleController = TextEditingController(text: existing?.title ?? '');
    final locationController = TextEditingController(
      text: existing?.location ?? '',
    );
    final types = ['Lecture', 'Meeting', 'Availability', 'Exam', 'Other'];
    String selectedType = isEdit
        ? (types.firstWhere(
            (t) => t.toLowerCase() == existing.type.toLowerCase(),
            orElse: () => 'Other',
          ))
        : 'Lecture';

    // Parse existing time or default to 09:00
    TimeOfDay startTime = const TimeOfDay(hour: 9, minute: 0);
    if (isEdit && existing.rawTime.isNotEmpty) {
      final parts = existing.rawTime.split(':');
      if (parts.length >= 2) {
        startTime = TimeOfDay(
          hour: int.tryParse(parts[0]) ?? 9,
          minute: int.tryParse(parts[1]) ?? 0,
        );
      }
    }

    bool submitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final sheetTheme = Theme.of(ctx);
            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                20,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: sheetTheme.colorScheme.outlineVariant,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      isEdit ? 'Edit Event' : 'Add Event',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: sheetTheme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: titleController,
                      decoration: InputDecoration(
                        hintText: 'Event title',
                        hintStyle: TextStyle(
                          color: sheetTheme.colorScheme.onSurfaceVariant,
                        ),
                        filled: true,
                        fillColor:
                            sheetTheme.colorScheme.surfaceContainerLowest,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(
                            color: sheetTheme.colorScheme.outlineVariant,
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(
                            color: sheetTheme.colorScheme.outlineVariant,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: locationController,
                      decoration: InputDecoration(
                        hintText: 'Location / description',
                        hintStyle: TextStyle(
                          color: sheetTheme.colorScheme.onSurfaceVariant,
                        ),
                        filled: true,
                        fillColor:
                            sheetTheme.colorScheme.surfaceContainerLowest,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(
                            color: sheetTheme.colorScheme.outlineVariant,
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(
                            color: sheetTheme.colorScheme.outlineVariant,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Type',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: sheetTheme
                                      .colorScheme
                                      .surfaceContainerLowest,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color:
                                        sheetTheme.colorScheme.outlineVariant,
                                  ),
                                ),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    value: selectedType,
                                    isExpanded: true,
                                    items: types
                                        .map(
                                          (e) => DropdownMenuItem(
                                            value: e,
                                            child: Text(e),
                                          ),
                                        )
                                        .toList(),
                                    onChanged: (v) {
                                      setSheetState(() => selectedType = v!);
                                    },
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Start Time',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 6),
                              GestureDetector(
                                onTap: () async {
                                  final picked = await showTimePicker(
                                    context: ctx,
                                    initialTime: startTime,
                                  );
                                  if (picked != null) {
                                    setSheetState(() => startTime = picked);
                                  }
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 14,
                                  ),
                                  decoration: BoxDecoration(
                                    color: sheetTheme
                                        .colorScheme
                                        .surfaceContainerLowest,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color:
                                          sheetTheme.colorScheme.outlineVariant,
                                    ),
                                  ),
                                  child: Text(
                                    startTime.format(ctx),
                                    style: const TextStyle(fontSize: 14),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: submitting
                            ? null
                            : () async {
                                if (titleController.text.trim().isEmpty) return;
                                setSheetState(() => submitting = true);
                                try {
                                  final eventDate = DateTime(
                                    _currentMonth.year,
                                    _currentMonth.month,
                                    _selectedDay,
                                  );
                                  final dateStr =
                                      '${eventDate.year}-${eventDate.month.toString().padLeft(2, '0')}-${eventDate.day.toString().padLeft(2, '0')}';
                                  final timeStr =
                                      '${startTime.hour.toString().padLeft(2, '0')}:${startTime.minute.toString().padLeft(2, '0')}';

                                  // Check connectivity
                                  final online = await ConnectivityService
                                      .instance
                                      .isOnline;
                                  final eventBody = {
                                    'title': titleController.text.trim(),
                                    'date': dateStr,
                                    'time': timeStr,
                                    'type': selectedType.toLowerCase(),
                                    'description': locationController.text
                                        .trim(),
                                  };

                                  if (isEdit) {
                                    if (online) {
                                      await ApiService().updateCalendarEvent(
                                        existing.id,
                                        eventBody,
                                      );
                                    } else {
                                      await AppDatabase.instance
                                          .enqueueMutation(
                                            path: '/_offline/calendar-event',
                                            method: 'POST',
                                            body: {
                                              'action': 'update',
                                              'eventId': existing.id,
                                              ...eventBody,
                                            },
                                            feature: 'calendar',
                                          );
                                    }
                                  } else {
                                    if (online) {
                                      await ApiService().createCalendarEvent(
                                        eventBody,
                                      );
                                    } else {
                                      await AppDatabase.instance
                                          .enqueueMutation(
                                            path: '/_offline/calendar-event',
                                            method: 'POST',
                                            body: {
                                              'action': 'create',
                                              ...eventBody,
                                            },
                                            feature: 'calendar',
                                          );
                                    }
                                  }
                                  if (!ctx.mounted) return;
                                  Navigator.pop(ctx);
                                  if (online) {
                                    _loadData();
                                  } else {
                                    AppToast.success(
                                      ctx,
                                      'Event ${isEdit ? 'updated' : 'created'} offline — will sync when connected',
                                    );
                                  }
                                } catch (e) {
                                  setSheetState(() => submitting = false);
                                  if (!ctx.mounted) return;
                                  AppToast.error(ctx, 'Error: $e');
                                }
                              },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: submitting
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                isEdit ? 'Save Changes' : 'Add Event',
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _deleteEvent(_CalendarEvent event) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Event'),
        content: Text('Delete "${event.title}"? This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      // Check connectivity
      final online = await ConnectivityService.instance.isOnline;

      if (online) {
        await ApiService().deleteCalendarEvent(event.id);
        _loadData();
      } else {
        // Queue delete for later
        await AppDatabase.instance.enqueueMutation(
          path: '/_offline/calendar-event',
          method: 'POST',
          body: {'action': 'delete', 'eventId': event.id},
          feature: 'calendar',
        );
        if (!mounted) return;
        AppToast.success(
          context,
          'Event deletion queued — will delete when connected',
        );
      }
    } catch (e) {
      if (!mounted) return;
      // If delete failed, queue it for retry
      try {
        await AppDatabase.instance.enqueueMutation(
          path: '/_offline/calendar-event',
          method: 'POST',
          body: {'action': 'delete', 'eventId': event.id},
          feature: 'calendar',
        );
        if (!mounted) return;
        AppToast.warning(
          context,
          'Connection lost — deletion queued for retry',
        );
      } catch (_) {
        if (!mounted) return;
        AppToast.error(
          context,
          userMessage(e, fallback: 'Error deleting event: '),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text(
          'Calendar',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
          tooltip: 'Back',
        ),
      ),
      body: SafeArea(
        child: _loading
            ? const Padding(
                padding: EdgeInsets.all(16),
                child: SkeletonListTiles(count: 7, showAvatar: false),
              )
            : _error != null
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.error_outline,
                      size: 48,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton(
                      onPressed: _loadData,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              )
            : Column(
                children: [
                  const SizedBox(height: 16),
                  _buildMonthNavigation(),
                  const SizedBox(height: 12),
                  _buildCalendarGrid(),
                  const Divider(height: 32),
                  Expanded(child: _buildEventsList()),
                ],
              ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showAddEventDialog,
        backgroundColor: AppColors.primary,
        child: const Icon(Icons.add, color: Colors.white),
      ),
    );
  }

  Widget _buildMonthNavigation() {
    final theme = Theme.of(context);
    final months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          GestureDetector(
            onTap: _previousMonth,
            child: Icon(Icons.chevron_left, color: theme.colorScheme.onSurface),
          ),
          const SizedBox(width: 16),
          Text(
            '${months[_currentMonth.month - 1]} ${_currentMonth.year}',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(width: 16),
          GestureDetector(
            onTap: _nextMonth,
            child: Icon(
              Icons.chevron_right,
              color: theme.colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCalendarGrid() {
    final theme = Theme.of(context);
    final daysOfWeek = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];
    final firstDay = DateTime(_currentMonth.year, _currentMonth.month, 1);
    final daysInMonth = DateTime(
      _currentMonth.year,
      _currentMonth.month + 1,
      0,
    ).day;
    final startWeekday = firstDay.weekday % 7;

    final previousMonthDays = DateTime(
      _currentMonth.year,
      _currentMonth.month,
      0,
    ).day;

    final eventDays = _daysWithEvents;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          Row(
            children: daysOfWeek
                .map(
                  (d) => Expanded(
                    child: Center(
                      child: Text(
                        d,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 8),
          ...List.generate(((startWeekday + daysInMonth) / 7).ceil(), (week) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: List.generate(7, (day) {
                  final cellIndex = week * 7 + day;
                  final dayNum = cellIndex - startWeekday + 1;

                  if (dayNum < 1) {
                    final prevDay = previousMonthDays + dayNum;
                    return _buildDayCell(prevDay, isOtherMonth: true);
                  }
                  if (dayNum > daysInMonth) {
                    return _buildDayCell(
                      dayNum - daysInMonth,
                      isOtherMonth: true,
                    );
                  }
                  return _buildDayCell(
                    dayNum,
                    isSelected: dayNum == _selectedDay,
                    hasEvent: eventDays.contains(dayNum),
                  );
                }),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildDayCell(
    int day, {
    bool isSelected = false,
    bool isOtherMonth = false,
    bool hasEvent = false,
  }) {
    final theme = Theme.of(context);
    return Expanded(
      child: GestureDetector(
        onTap: isOtherMonth ? null : () => setState(() => _selectedDay = day),
        child: Container(
          height: 40,
          margin: const EdgeInsets.symmetric(horizontal: 2),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.primary : Colors.transparent,
            shape: BoxShape.circle,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '$day',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w400,
                  color: isSelected
                      ? Colors.white
                      : isOtherMonth
                      ? theme.colorScheme.outline
                      : theme.colorScheme.onSurface,
                ),
              ),
              if (hasEvent && !isSelected)
                Container(
                  width: 4,
                  height: 4,
                  margin: const EdgeInsets.only(top: 2),
                  decoration: const BoxDecoration(
                    color: AppColors.primary,
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEventsList() {
    final theme = Theme.of(context);
    final dayNames = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    final monthNames = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final selectedDate = DateTime(
      _currentMonth.year,
      _currentMonth.month,
      _selectedDay,
    );
    final dayName = dayNames[(selectedDate.weekday - 1) % 7];
    final monthName = monthNames[selectedDate.month - 1];

    final events = _eventsForSelectedDay;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '$dayName, $monthName $_selectedDay',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              Text(
                '${events.length} Events',
                style: TextStyle(
                  fontSize: 14,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (events.isEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(top: 40),
                child: Column(
                  children: [
                    Icon(
                      Icons.event_available,
                      size: 48,
                      color: theme.colorScheme.outlineVariant,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'No events for this day',
                      style: TextStyle(
                        fontSize: 15,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            ...events.map(
              (e) => _EventCard(
                event: e,
                onEdit: () => _showEventDialog(existing: e),
                onDelete: () => _deleteEvent(e),
              ),
            ),
        ],
      ),
    );
  }
}

class _CalendarEvent {
  final String id;
  final String time;
  final String title;
  final String type;
  final Color typeColor;
  final String duration;
  final String location;
  final DateTime? date;
  final String rawDate;
  final String rawTime;

  _CalendarEvent({
    required this.id,
    required this.time,
    required this.title,
    required this.type,
    required this.typeColor,
    required this.duration,
    required this.location,
    this.date,
    required this.rawDate,
    required this.rawTime,
  });

  factory _CalendarEvent.fromJson(Map<String, dynamic> json) {
    final type = (json['type'] as String?) ?? 'other';
    Color typeColor;
    switch (type.toLowerCase()) {
      case 'class':
      case 'lecture':
        typeColor = AppColors.primary;
        break;
      case 'exam':
        typeColor = AppColors.error;
        break;
      case 'meeting':
        typeColor = Colors.purple;
        break;
      case 'holiday':
        typeColor = AppColors.secondary;
        break;
      default:
        typeColor = AppColors.accent;
    }

    DateTime? parsedDate;
    final dateStr = json['date'] as String?;
    final timeStr = json['time'] as String?;

    if (dateStr != null && dateStr.isNotEmpty) {
      if (timeStr != null && timeStr.isNotEmpty) {
        // Combine date and time: YYYY-MM-DD + HH:MM
        parsedDate = DateTime.tryParse('$dateStr $timeStr:00');
      } else {
        parsedDate = DateTime.tryParse(dateStr);
      }
    }

    String displayTime = '';
    if (parsedDate != null) {
      final h = parsedDate.hour;
      final m = parsedDate.minute;
      final period = h >= 12 ? 'PM' : 'AM';
      final h12 = h == 0 ? 12 : (h > 12 ? h - 12 : h);
      displayTime =
          '${h12.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')} $period';
    }

    return _CalendarEvent(
      id: (json['id'] as String?) ?? '',
      time: displayTime,
      title: json['title'] ?? '',
      type: type[0].toUpperCase() + type.substring(1),
      typeColor: typeColor,
      duration: '', // Backend doesn't provide duration
      location: json['description'] ?? '',
      date: parsedDate,
      rawDate: dateStr ?? '',
      rawTime: timeStr ?? '',
    );
  }
}

class _EventCard extends StatelessWidget {
  final _CalendarEvent event;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  const _EventCard({required this.event, this.onEdit, this.onDelete});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 56,
            child: Text(
              event.time,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Container(
            width: 3,
            height: 80,
            margin: const EdgeInsets.only(right: 14),
            decoration: BoxDecoration(
              color: event.typeColor,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: theme.colorScheme.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: event.typeColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          event.type,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: event.typeColor,
                          ),
                        ),
                      ),
                      const Spacer(),
                      if (onEdit != null || onDelete != null)
                        PopupMenuButton<String>(
                          icon: Icon(
                            Icons.more_vert,
                            size: 18,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          padding: EdgeInsets.zero,
                          itemBuilder: (_) => [
                            if (onEdit != null)
                              const PopupMenuItem(
                                value: 'edit',
                                child: Row(
                                  children: [
                                    Icon(Icons.edit_outlined, size: 18),
                                    SizedBox(width: 8),
                                    Text('Edit'),
                                  ],
                                ),
                              ),
                            if (onDelete != null)
                              const PopupMenuItem(
                                value: 'delete',
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.delete_outline,
                                      size: 18,
                                      color: Colors.red,
                                    ),
                                    SizedBox(width: 8),
                                    Text(
                                      'Delete',
                                      style: TextStyle(color: Colors.red),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                          onSelected: (value) {
                            if (value == 'edit') onEdit?.call();
                            if (value == 'delete') onDelete?.call();
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    event.title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      if (event.duration.isNotEmpty) ...[
                        Icon(
                          Icons.access_time,
                          size: 14,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          event.duration,
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: 12),
                      ],
                      if (event.location.isNotEmpty) ...[
                        Icon(
                          Icons.location_on_outlined,
                          size: 14,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            event.location,
                            style: TextStyle(
                              fontSize: 12,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
