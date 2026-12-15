// Creates a new, self-contained Flutter app from templates/starter, with the
// SELECTED toolkit source files COPIED into it. The app never depends on the
// toolkit: no path/git dependency, no symlink, imports rewritten to
// package:<app>/toolkit/... — delete or move the toolkit and the app still
// builds. The copied files are the app's own code; edit them freely.
//
//   dart run tool/create_app.dart my_app --dir C:/hackathon --title "Green Route" --org com.team
//   dart run tool/create_app.dart my_app --with time_slot_picker,role_access,14_ai
//   dart run tool/create_app.dart my_app --platforms android,ios,web
//   dart run tool/create_app.dart my_app --all        # every toolkit file (browsing only)
//
// What it does:
//   1. `flutter create` (empty app) for the chosen platforms.
//   2. Copies into lib/toolkit/ ONLY the toolkit files the starter uses plus
//      the components named with --with (folders, lib-relative paths or
//      unique file names), and every toolkit file those import. Add more
//      later with tool/add_component.dart. --all copies everything.
//   3. Copies templates/starter (lib/features + test/) — a three-tab app
//      with a dashboard, a persisted CRUD list with a form, priority scoring
//      and settings — replacing {{app_name}} / {{app_title}}.
//   4. Copies the toolkit tests that cover the copied files into
//      test/toolkit/ and the toolkit's analysis_options.yaml.
//   5. Adds the pub packages the copied code imports to pubspec.yaml and
//      uses the toolkit's Dart SDK constraint (the copied code's language
//      version).
//   6. Android: enables core library desugaring if the reminders plugin
//      (flutter_local_notifications) was copied, or the APK build fails.
//      Copies supabase/functions/ai-complete if the Supabase AI client
//      (14_ai/ai_edge_function_client.dart) was copied.
//   7. Runs `flutter pub get`.
// Then: cd into the app, `flutter test`, `flutter run`.
//
// No packages needed: dart:io only.

import 'dart:io';

import 'src/vendor.dart';

Future<void> main(List<String> args) async {
  if (args.isEmpty || args.first.startsWith('-')) {
    stderr.writeln(
      'Usage: dart run tool/create_app.dart <app_name> '
      '[--dir <parent>] [--title "<Title>"] [--org <org>] '
      '[--platforms android,ios,web,windows] [--with <component,...>] [--all]',
    );
    exit(64);
  }
  final name = args.first;
  if (!RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(name)) {
    stderr.writeln('App name must be lower_snake_case (got "$name").');
    exit(64);
  }
  String option(String flag, String fallback) {
    final i = args.indexOf(flag);
    return i >= 0 && i + 1 < args.length ? args[i + 1] : fallback;
  }

  final toolkitRoot = File.fromUri(Platform.script).parent.parent.absolute;
  final parent = Directory(option('--dir', Directory.current.path)).absolute;
  final title = option('--title', _titleCase(name));
  final org = option('--org', 'com.example');
  final platforms = option('--platforms', 'android,ios,web,windows');
  // Selective copying is the default; --minimal is kept as a no-op alias.
  final copyAll = args.contains('--all');
  final withSpecs = option('--with', '')
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  final appDir = Directory('${parent.path}${Platform.pathSeparator}$name');

  // Check --with names before anything is created on disk.
  final vendor = Vendor(toolkitRoot, appDir, name);
  final List<String> requested;
  try {
    requested = [for (final s in withSpecs) ...vendor.resolve(s)];
  } on ArgumentError catch (e) {
    stderr.writeln(e.message);
    exit(64);
  }

  if (appDir.existsSync()) {
    stderr.writeln('${appDir.path} already exists — choose another name.');
    exit(1);
  }
  parent.createSync(recursive: true);

  stdout.writeln('1/7 flutter create $name ($platforms)');
  await run('flutter', [
    'create',
    '--empty',
    '--no-pub',
    '--org',
    org,
    '--platforms',
    platforms,
    '--project-name',
    name,
    appDir.path,
  ]);

  stdout.writeln('2/7 copying templates/starter');
  final template = Directory('${toolkitRoot.path}/templates/starter');
  final starterNeeds = <String>{};
  for (final entity in template.listSync(recursive: true)) {
    if (entity is! File) continue;
    final relative = entity.path.substring(template.path.length + 1);
    final text = entity
        .readAsStringSync()
        .replaceAll('{{app_name}}', name)
        .replaceAll('{{app_title}}', title);
    starterNeeds.addAll(vendor.toolkitImportsIn(text));
    File('${appDir.path}/$relative')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(vendor.rewrite(text));
  }
  final defaultTest = File('${appDir.path}/test/widget_test.dart');
  if (defaultTest.existsSync()) defaultTest.deleteSync();

  final files = copyAll
      ? vendor.allLibFiles().toSet()
      : vendor.closure({...starterNeeds, ...requested});
  stdout.writeln(
    '3/7 copying ${files.length} toolkit files into lib/toolkit/'
    '${copyAll ? ' (--all)' : ' (only what the starter and --with need)'}',
  );
  vendor.copyLib(files);

  stdout.writeln('4/7 copying toolkit tests and lint rules');
  final tests = vendor.copyTests();
  stdout.writeln('    ${tests.length} test files into test/toolkit/');
  final lints = File(
    '${toolkitRoot.path}/analysis_options.yaml',
  ).readAsStringSync();
  File(
    '${appDir.path}/analysis_options.yaml',
  ).writeAsStringSync(appAnalysisOptions(lints));

  stdout.writeln('5/7 adding packages to pubspec.yaml');
  useToolkitSdk(toolkitRoot, appDir);
  final added = vendor.syncPubspec(alwaysAdd: {'cupertino_icons'});
  stdout.writeln('    ${added.join(', ')}');

  stdout.writeln('6/7 platform settings');
  if (added.contains('flutter_local_notifications') &&
      enableDesugaring(File('${appDir.path}/android/app/build.gradle.kts'))) {
    stdout.writeln('    Android: core library desugaring enabled');
  }
  if (copyAiFunction(toolkitRoot, appDir)) {
    stdout.writeln('    copied supabase/functions/ai-complete');
  }

  stdout.writeln('7/7 flutter pub get');
  await run('flutter', ['pub', 'get'], workingDirectory: appDir.path);

  stdout
    ..writeln('\nDone: ${appDir.path}')
    ..writeln('  lib/features/  your app (start here)')
    ..writeln('  lib/toolkit/   copied building blocks — your code now')
    ..writeln('  cd ${appDir.path}')
    ..writeln('  flutter test')
    ..writeln('  flutter run')
    ..writeln('Next steps: see QUICK_START.md in the toolkit.');
}

String _titleCase(String snake) => snake
    .split('_')
    .where((w) => w.isNotEmpty)
    .map((w) => w[0].toUpperCase() + w.substring(1))
    .join(' ');

/// The toolkit's lint rules for a generated app: drops the toolkit-only
/// `templates/**` and `.claude/**` exclusions (and their comments) but keeps any other excludes
/// (newer Flutter versions add `build/**` on their own). Removes the
/// `exclude:` key entirely when nothing is left, so the YAML stays valid.
String appAnalysisOptions(String lints) {
  final lines = lints.split(RegExp(r'\r?\n'));
  final out = <String>[];
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (const {'- templates/**', '- .claude/**'}.contains(line.trim())) {
      while (out.isNotEmpty && out.last.trimLeft().startsWith('#')) {
        out.removeLast();
      }
      continue;
    }
    out.add(line);
  }
  // An `exclude:` with no list items under it is invalid: drop it.
  for (var i = 0; i < out.length; i++) {
    if (out[i].trim() != 'exclude:') continue;
    final next = i + 1 < out.length ? out[i + 1].trim() : '';
    if (!next.startsWith('- ')) out.removeAt(i);
    break;
  }
  return '${out.join('\n').trimRight()}\n';
}
