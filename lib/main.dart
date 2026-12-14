import 'dart:async';

import 'package:flutter/material.dart';

import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taskee/app/theme/app_theme.dart';
import 'package:taskee/features/note/data/datasource/hive_note_local_datasource.dart';
import 'package:taskee/features/note/presentation/bloc/note_bloc.dart';
import 'package:taskee/features/note/presentation/bloc/note_event.dart';
import 'package:taskee/features/shared/cubit/tab_cubit.dart';
import 'package:taskee/features/note/data/datasource/note_local_datasource.dart';
import 'package:taskee/features/sync/sync_repository.dart';
import 'package:taskee/features/todo/data/datasource/todo_local_datasource.dart';
import 'package:taskee/features/todo/data/datasource/notification_service.dart';
import 'package:taskee/features/todo/presentation/bloc/todo_bloc.dart';
import 'package:taskee/app/routing/go_router.dart';
import 'package:taskee/features/todo/presentation/bloc/todo_event.dart';
import 'package:taskee/di/dependency_injection.dart';
import 'package:taskee/features/todo/data/datasource/hive_todo_local_datasource.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();

  final hiveTodoLocalDataSource = HiveTodoLocalDataSource();
  await hiveTodoLocalDataSource.initialize();

  final hiveNoteLocalDatasource = HiveNoteLocalDatasource();
  await hiveNoteLocalDatasource.initialize();
  await NotificationService().init();

  final prefs = await SharedPreferences.getInstance();
  configureDependencies(
    hiveTodoLocalDataSource: hiveTodoLocalDataSource,
    hiveNoteLocalDatasource: hiveNoteLocalDatasource,
    prefs: prefs,
  );

  // ← load saved tab before app starts
  final savedTab = prefs.getInt('selected_tab') ?? 0;

  runApp(MyApp(initialTab: savedTab));
}

class MyApp extends StatefulWidget {
  final int initialTab;
  const MyApp({super.key, required this.initialTab});

  @override
  MyAppState createState() => MyAppState();
}

class MyAppState extends State<MyApp> with WidgetsBindingObserver {
  final TodoBloc todoBloc = getIt<TodoBloc>();
  final NoteBloc noteBloc = getIt<NoteBloc>();
  Timer? _syncTimer;
  Timer? _debounce;
  final List<StreamSubscription<void>> _subs = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // shortcut: polling, not push; fine for one user, move to SSE if latency matters.
    _syncTimer = Timer.periodic(const Duration(seconds: 30), (_) => _sync());
    _sync();
    // Sync shortly after any write; the delay batches quick successive edits.
    for (final changes in [getIt<TodoLocalDataSource>().changes, getIt<NoteLocalDatasource>().changes]) {
      _subs.add(changes.listen((_) {
        _debounce?.cancel();
        _debounce = Timer(const Duration(seconds: 2), _sync);
      }));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _sync();
  }

  Future<void> _sync() async {
    try {
      if (await getIt<SyncRepository>().sync()) {
        todoBloc.add(TodoStartedEvent());
        noteBloc.add(NoteStartedEvent());
      }
    } catch (e) {
      // Offline or server down is normal; the next tick retries.
      debugPrint('sync failed: $e');
    }
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    _debounce?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    WidgetsBinding.instance.removeObserver(this);
    Hive.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => TabCubit(initialTab: widget.initialTab)),
        BlocProvider(create: (_) => todoBloc..add(TodoStartedEvent())),
        BlocProvider(create: (_) => noteBloc..add(NoteStartedEvent())),
      ],
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => FocusManager.instance.primaryFocus?.unfocus(),

        child: MaterialApp.router(
          title: 'Taskee',
          theme: AppTheme.dark,
          debugShowCheckedModeBanner: false,
          routerConfig: goRouter,
        ),
      ),
    );
  }
}
