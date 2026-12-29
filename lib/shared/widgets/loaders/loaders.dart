/// Everything the app uses to show that something is on its way.
///
/// Choosing between them is a question of what the user is waiting for:
///
/// | Situation                                   | Use                  |
/// |---------------------------------------------|----------------------|
/// | Content whose shape is known (screen, list) | `ShimmerBox` & co.   |
/// | A whole dashboard                           | `DashboardSkeleton`  |
/// | An in-place wait in a button/field/dropdown | `AppSpinner`         |
/// | A write the user just triggered             | `AppLoadingDialog`   |
/// | App start, where the destination is unknown | `AppLoadingView`     |
library;

export 'app_loading.dart';
export 'app_shimmer.dart';
export 'dashboard_skeleton.dart';
export 'list_shimmer.dart';
export 'loading_widget.dart';
