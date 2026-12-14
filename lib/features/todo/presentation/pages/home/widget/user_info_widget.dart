import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:taskee/features/note/presentation/bloc/note_bloc.dart';
import 'package:taskee/features/note/presentation/bloc/note_event.dart';
import 'package:taskee/features/todo/presentation/bloc/todo_bloc.dart';
import 'package:taskee/features/todo/presentation/bloc/todo_event.dart';
import 'package:taskee/app/extension/size_extension.dart';
import 'package:taskee/app/extension/widget_padding_extension.dart';
import 'package:taskee/app/theme/app_assets.dart';
import 'package:taskee/app/theme/app_colors.dart';
import 'package:taskee/app/theme/app_typography.dart';
import 'package:taskee/di/dependency_injection.dart';
import 'package:taskee/features/sync/sync_repository.dart';

Future<void> _showSyncDialog(BuildContext appContext) async {
  final sync = getIt<SyncRepository>();
  final controller = TextEditingController(text: sync.url ?? '');
  String? status;
  await showDialog<void>(
    context: appContext,
    builder: (_) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('Sync server'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: controller,
              decoration: const InputDecoration(hintText: 'http://100.x.y.z:8787'),
            ),
            if (status != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(status!)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
          TextButton(
            onPressed: () async {
              await sync.setUrl(controller.text);
              setState(() => status = 'Syncing…');
              try {
                if (await sync.sync()) {
                  appContext.read<TodoBloc>().add(TodoStartedEvent());
                  appContext.read<NoteBloc>().add(NoteStartedEvent());
                }
                setState(() => status = 'Synced.');
              } catch (e) {
                setState(() => status = 'Failed: $e');
              }
            },
            child: const Text('Save & sync'),
          ),
        ],
      ),
    ),
  );
}

class UserInfoWidget extends StatelessWidget {
  const UserInfoWidget({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Plan your Day !', style: AppTypography.h2).paddingAll(20),
        Row(
          children: [
            SizedBox(
              width: 50,
              height: 50,

              child: ClipRRect(
                borderRadius: BorderRadiusGeometry.only(
                  topLeft: Radius.circular(30),
                  bottomLeft: Radius.circular(30),
                  bottomRight: Radius.circular(30),
                  topRight: Radius.circular(12),
                ),

                child: Image.asset(AppAssets.profileImg, fit: BoxFit.cover),
              ),
            ),
            14.kW,
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Hi, Good Morning',
                  style: AppTypography.bodyMd.copyWith(color: AppColors.kgrey),
                ),
                Text('Jacobe', style: AppTypography.h2),
              ],
            ),
            14.kW,
            GestureDetector(
              onTap: () => _showSyncDialog(context),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white10,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Icon(Icons.sync, color: Colors.white54, size: 16),
              ),
            ),
          ],
        ).paddingOnly(left: 20),
      ],
    );
  }
}
