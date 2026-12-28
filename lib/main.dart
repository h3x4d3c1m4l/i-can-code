import 'package:flutter/widgets.dart';
import 'package:get_it/get_it.dart';
import 'package:i_can_code/app.dart';
import 'package:i_can_code/app_info.dart';
import 'package:i_can_code/routing/app_router.dart';
import 'package:i_can_code/services/bootstrap_status.dart';
import 'package:i_can_code/services/changelog/update_notice.dart';
import 'package:i_can_code/services/color_vision_controller.dart';
import 'package:i_can_code/services/editor_settings.dart';
import 'package:i_can_code/services/error_reporting.dart';
import 'package:i_can_code/services/feature_toggles.dart';
import 'package:i_can_code/services/folder_store.dart';
import 'package:i_can_code/services/licenses/bundled_licenses.dart';
import 'package:i_can_code/services/locale_controller.dart';
import 'package:i_can_code/services/mobile_browser_warning.dart';
import 'package:i_can_code/services/now_clock.dart';
import 'package:i_can_code/services/pending_navigation_service.dart';
import 'package:i_can_code/services/progress/code_draft_store.dart';
import 'package:i_can_code/services/progress/progress_store.dart';
import 'package:i_can_code/services/python/python_attempt_runner.dart';
import 'package:i_can_code/services/python/python_runtime.dart';
import 'package:i_can_code/services/quiz/quiz_store.dart';
import 'package:i_can_code/services/startup_progress/startup_progress.dart';
import 'package:i_can_code/services/theme_mode_controller.dart';
import 'package:i_can_code/services/tour_store.dart';

Future<void> main() => runReportingErrors(() async {
  WidgetsFlutterBinding.ensureInitialized();
  setupServices();

  // The only I/O before the first frame. The two controllers cannot wait for the
  // initialization screen: that screen is itself themed and localized, so
  // reading them there would paint it in the wrong mode and the wrong language
  // and then flip. The package info could have waited, but it is one small
  // same-origin file and reading it here is what spares the home screen a
  // loading state for a version string. All three swallow their own failure and
  // fall back, so there is nothing here for a retry to do.
  await Future.wait([
    GetIt.I<ThemeModeController>().load(),
    GetIt.I<LocaleController>().load(),
    loadPackageInfo(),
  ]);

  runApp(withErrorReporting(const ICanCodeApp()));
});

/// Registers the app-wide singletons before the widget tree is built.
///
/// MUST do no I/O: work that can fail or take time belongs to the initialization
/// screen, which can show progress and offer a retry.
///
/// [Course] is deliberately absent — the initialization screen registers it once
/// loaded, so reaching any screen past it guarantees it is there.
void setupServices() {
  final python = createPythonRuntime();
  final progress = ProgressStore();
  final clock = NowClock();

  // A callback and nothing else: the texts are read when the licence screen
  // first asks for them.
  registerBundledLicenses();

  GetIt.I
    ..registerSingleton<AppRouter>(AppRouter())
    ..registerSingleton<BootstrapStatus>(BootstrapStatus())
    ..registerSingleton<PendingNavigationService>(PendingNavigationService())
    ..registerSingleton<LocaleController>(LocaleController())
    ..registerSingleton<ThemeModeController>(ThemeModeController())
    ..registerSingleton<ColorVisionController>(ColorVisionController())
    ..registerSingleton<ProgressStore>(progress)
    ..registerSingleton<CodeDraftStore>(CodeDraftStore())
    ..registerSingleton<NowClock>(clock)
    ..registerSingleton<QuizStore>(QuizStore(progress: progress, clock: clock))
    ..registerSingleton<TourStore>(TourStore())
    ..registerSingleton<FeatureToggles>(FeatureToggles())
    ..registerSingleton<MobileBrowserWarning>(MobileBrowserWarning())
    ..registerSingleton<UpdateNotice>(UpdateNotice())
    ..registerSingleton<StartupProgress>(StartupProgress())
    ..registerSingleton<EditorSettings>(EditorSettings())
    ..registerSingleton<FolderStore>(FolderStore())
    ..registerSingleton<PythonRuntime>(python)
    ..registerSingleton<PythonAttemptRunner>(PythonAttemptRunner(python));
}
