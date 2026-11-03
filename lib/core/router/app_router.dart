import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/data/auth_repository.dart';
import '../../features/auth/screens/login_screen.dart';
import '../../features/auth/screens/register_screen.dart';
import '../../features/batches/screens/assign_orders_screen.dart';
import '../../features/batches/screens/batch_detail_screen.dart';
import '../../features/batches/screens/batch_form_screen.dart';
import '../../features/batches/screens/batches_tab.dart';
import '../../features/customers/screens/customer_detail_screen.dart';
import '../../features/customers/screens/customer_form_screen.dart';
import '../../features/customers/screens/customers_tab.dart';
import '../../features/ingredients/screens/ingredient_detail_screen.dart';
import '../../features/ingredients/screens/ingredient_form_screen.dart';
import '../../features/ingredients/screens/ingredients_screen.dart';
import '../../features/orders/screens/order_detail_screen.dart';
import '../../features/orders/screens/order_form_screen.dart';
import '../../features/orders/screens/orders_tab.dart';
import '../../features/products/screens/product_detail_screen.dart';
import '../../features/products/screens/product_form_screen.dart';
import '../../features/products/screens/products_screen.dart';
import '../../features/purchases/screens/purchases_screen.dart';
import '../../features/purchases/screens/shopping_screen.dart';
import '../../features/reports/screens/report_screen.dart';
import '../../features/settings/screens/settings_tab.dart';
import '../../features/stores/data/store_session.dart';
import '../../features/toppings/screens/topping_detail_screen.dart';
import '../../features/toppings/screens/topping_form_screen.dart';
import '../../features/toppings/screens/toppings_screen.dart';
import '../../features/stores/screens/add_store_screen.dart';
import '../../features/stores/screens/create_store_screen.dart';
import '../../features/stores/screens/join_store_screen.dart';
import '../../features/stores/screens/members_screen.dart';
import '../../features/stores/screens/store_gate.dart';
import '../shell/app_shell.dart';

/// Đường dẫn 4 tab của khung app chính.
const _tabPaths = ['/orders', '/batches', '/customers', '/settings'];

/// Navigator gốc: màn chi tiết / form mở trên đây để che thanh tab.
final _rootNavigatorKey = GlobalKey<NavigatorState>();

/// Điều hướng của app.
/// - Chưa đăng nhập → /login (hoặc /register).
/// - Đã đăng nhập, chưa có cửa hàng đang làm việc → / : StoreGate
///   (Bắt đầu / Chờ duyệt / Chọn cửa hàng).
/// - Đang làm việc ở một cửa hàng → khung 4 tab (/orders, /batches, /customers, /settings).
/// Tự chạy lại khi trạng thái đăng nhập hoặc cửa hàng đổi.
GoRouter createRouter(AuthRepository auth, StoreSession session) {
  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/',
    refreshListenable: Listenable.merge([auth, session]),
    redirect: (context, state) {
      final location = state.matchedLocation;
      final onAuthPage = location == '/login' || location == '/register';
      if (!auth.isLoggedIn) return onAuthPage ? null : '/login';
      if (onAuthPage) return '/';

      final ready = session.stage == StoreStage.ready;
      final inTabs = _tabPaths.any(location.startsWith);
      if (inTabs && !ready) return '/';
      if (location == '/' && ready) return '/orders';
      return null;
    },
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => LoginScreen(auth: auth),
      ),
      GoRoute(
        path: '/register',
        builder: (context, state) => RegisterScreen(auth: auth),
      ),
      GoRoute(
        path: '/',
        builder: (context, state) => StoreGate(auth: auth, session: session),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) => AppShell(session: session, navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/orders',
                builder: (context, state) => OrdersTab(session: session),
                routes: [
                  GoRoute(
                    path: 'new',
                    parentNavigatorKey: _rootNavigatorKey,
                    builder: (context, state) => OrderFormScreen(
                      session: session,
                      auth: auth,
                      presetBatchId: state.uri.queryParameters['batch'],
                    ),
                  ),
                  GoRoute(
                    path: ':id',
                    parentNavigatorKey: _rootNavigatorKey,
                    builder: (context, state) => OrderDetailScreen(orderId: state.pathParameters['id']!, auth: auth),
                    routes: [
                      GoRoute(
                        path: 'edit',
                        parentNavigatorKey: _rootNavigatorKey,
                        builder: (context, state) => OrderFormScreen(
                          session: session,
                          auth: auth,
                          orderId: state.pathParameters['id'],
                          presetBatchId: state.uri.queryParameters['batch'],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/batches',
                builder: (context, state) => BatchesTab(session: session),
                routes: [
                  GoRoute(
                    path: 'new',
                    parentNavigatorKey: _rootNavigatorKey,
                    builder: (context, state) => BatchFormScreen(session: session),
                  ),
                  GoRoute(
                    path: ':id',
                    parentNavigatorKey: _rootNavigatorKey,
                    builder: (context, state) => BatchDetailScreen(batchId: state.pathParameters['id']!, auth: auth),
                    routes: [
                      GoRoute(
                        path: 'assign',
                        parentNavigatorKey: _rootNavigatorKey,
                        builder: (context, state) => AssignOrdersScreen(batchId: state.pathParameters['id']!),
                      ),
                      GoRoute(
                        path: 'edit',
                        parentNavigatorKey: _rootNavigatorKey,
                        builder: (context, state) =>
                            BatchFormScreen(session: session, batchId: state.pathParameters['id']),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/customers',
                builder: (context, state) => CustomersTab(session: session),
                routes: [
                  // Mở toàn màn hình (đè lên thanh tab), có nút quay lại.
                  GoRoute(
                    path: 'new',
                    parentNavigatorKey: _rootNavigatorKey,
                    builder: (context, state) => CustomerFormScreen(session: session),
                  ),
                  GoRoute(
                    path: ':id',
                    parentNavigatorKey: _rootNavigatorKey,
                    builder: (context, state) => CustomerDetailScreen(customerId: state.pathParameters['id']!),
                    routes: [
                      GoRoute(
                        path: 'edit',
                        parentNavigatorKey: _rootNavigatorKey,
                        builder: (context, state) =>
                            CustomerFormScreen(session: session, customerId: state.pathParameters['id']),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/settings',
                builder: (context, state) => SettingsTab(auth: auth, session: session),
                routes: [
                  // Báo cáo tháng (bước 6.1) – toàn màn hình.
                  GoRoute(
                    path: 'reports',
                    parentNavigatorKey: _rootNavigatorKey,
                    builder: (context, state) => ReportScreen(session: session),
                  ),
                  GoRoute(
                    path: 'toppings',
                    parentNavigatorKey: _rootNavigatorKey,
                    builder: (context, state) => ToppingsScreen(session: session),
                    routes: [
                      GoRoute(
                        path: 'new',
                        parentNavigatorKey: _rootNavigatorKey,
                        builder: (context, state) => ToppingFormScreen(session: session),
                      ),
                      GoRoute(
                        path: ':id',
                        parentNavigatorKey: _rootNavigatorKey,
                        builder: (context, state) => ToppingDetailScreen(toppingId: state.pathParameters['id']!),
                        routes: [
                          GoRoute(
                            path: 'edit',
                            parentNavigatorKey: _rootNavigatorKey,
                            builder: (context, state) =>
                                ToppingFormScreen(session: session, toppingId: state.pathParameters['id']),
                          ),
                        ],
                      ),
                    ],
                  ),
                  GoRoute(
                    path: 'products',
                    parentNavigatorKey: _rootNavigatorKey,
                    builder: (context, state) => ProductsScreen(session: session),
                    routes: [
                      GoRoute(
                        path: 'new',
                        parentNavigatorKey: _rootNavigatorKey,
                        builder: (context, state) => ProductFormScreen(session: session),
                      ),
                      GoRoute(
                        path: ':id',
                        parentNavigatorKey: _rootNavigatorKey,
                        builder: (context, state) =>
                            ProductDetailScreen(session: session, productId: state.pathParameters['id']!),
                        routes: [
                          GoRoute(
                            path: 'edit',
                            parentNavigatorKey: _rootNavigatorKey,
                            builder: (context, state) =>
                                ProductFormScreen(session: session, productId: state.pathParameters['id']),
                          ),
                        ],
                      ),
                    ],
                  ),
                  GoRoute(
                    path: 'ingredients',
                    parentNavigatorKey: _rootNavigatorKey,
                    builder: (context, state) => IngredientsScreen(session: session),
                    routes: [
                      GoRoute(
                        path: 'new',
                        parentNavigatorKey: _rootNavigatorKey,
                        // extra = tên điền sẵn (từ bảng chọn nguyên liệu của công thức).
                        builder: (context, state) =>
                            IngredientFormScreen(session: session, initialName: state.extra as String?),
                      ),
                      GoRoute(
                        path: ':id',
                        parentNavigatorKey: _rootNavigatorKey,
                        builder: (context, state) => IngredientDetailScreen(ingredientId: state.pathParameters['id']!),
                        routes: [
                          GoRoute(
                            path: 'edit',
                            parentNavigatorKey: _rootNavigatorKey,
                            builder: (context, state) =>
                                IngredientFormScreen(session: session, ingredientId: state.pathParameters['id']),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
      GoRoute(path: '/stores/add', builder: (context, state) => const AddStoreScreen()),
      GoRoute(
        path: '/stores/create',
        builder: (context, state) => CreateStoreScreen(session: session),
      ),
      // Phiếu đi chợ (bước 5.1) – mở toàn màn hình (ngoài khung tab).
      GoRoute(
        path: '/purchases',
        builder: (context, state) => PurchasesScreen(session: session),
        routes: [
          GoRoute(
            path: ':id',
            builder: (context, state) => ShoppingScreen(purchaseId: state.pathParameters['id']!),
          ),
        ],
      ),
      GoRoute(path: '/stores/join', builder: (context, state) => const JoinStoreScreen()),
      GoRoute(
        path: '/members',
        builder: (context, state) => MembersScreen(session: session),
      ),
    ],
  );
}
