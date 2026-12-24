import 'package:mobo_expenses/shared/widgets/loaders/app_shimmer.dart';
import 'package:flutter/material.dart';
import 'package:mobo_expenses/features/home/category/widget/category_card.dart';
import 'package:mobo_expenses/provider/common_provider.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/constants.dart';
import '../../../shared/widgets/pagination/pagination_controls.dart';
import '../widget/floating_category.dart';
import 'category_details.dart';
import '../../../core/utils/responsive.dart';

class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key});

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  Future<void> _initialLoad() async {
    try {
      if (context.read<CommonProvider>().categoryList.isEmpty) {
        await context.read<CommonProvider>().getAllCategory(reset: true);
        await context.read<CommonProvider>().getFullTaxWithoutCompany();
      }
    } catch (e, st) {}
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _initialLoad());
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final provider = context.watch<CommonProvider>();

    return Scaffold(
      backgroundColor: isDark ? Colors.grey[900] : MoboColor.white,

      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: floatingActionButtonAddingCategory(context),

      body: RefreshIndicator(
        onRefresh: () async {
          await provider.getAllCategory(reset: true);
          await context.read<CommonProvider>().getFullTaxWithoutCompany();
        },
        child: Column(
          children: [
            Row(
              // Just the pager now, kept at the right edge.
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 20, right: 20, top: 7),
                  child: PaginationControls(
                    totalRecords: provider.totalRecords,
                    pageSize: provider.pageSize,
                    canGoToPreviousPage: provider.canGoPrevious,
                    canGoToNextPage: provider.canGoNext,
                    onPreviousPage: provider.previousPage,
                    onNextPage: provider.nextPage,
                    paginationText: provider.paginationText,
                    isDark: isDark,
                    theme: Theme.of(context),
                  ),
                ),
              ],
            ),

            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(left: 20, right: 20, top: 20),
                child: _buildBody(provider),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Decide UI
  Widget _buildBody(CommonProvider provider) {
    if (provider.isLoading || !provider.hasLoadedCategories) {
      return _buildLoadingGrid();
    }

    if (provider.categoryList.isEmpty) {
      return const Center(
        child: Text('No categories found', style: TextStyle(fontSize: 16)),
      );
    }

    return _buildCategoryGrid(provider);
  }

  /// Loading skeleton
  Widget _buildLoadingGrid() {
    return GridView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: 6,
      gridDelegate: categoryGridDelegate(context),
      itemBuilder: (_, __) => ShimmerCard(
        padding: MoboPadding.pagePadding,
        borderRadius: BorderRadius.circular(MoboRadius.card),
        child: const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Image / letter box
            ShimmerBox(
              height: 56,
              width: 56,
              borderRadius: BorderRadius.all(Radius.circular(10)),
            ),
            SizedBox(height: 10),
            // Name
            ShimmerLine(width: 90, height: 14),
            SizedBox(height: 4),
            // Code
            ShimmerLine(width: 50, height: 12),
          ],
        ),
      ),
    );
  }

  /// Category grid
  Widget _buildCategoryGrid(CommonProvider provider) {
    return GridView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: provider.categoryList.length,
      gridDelegate: categoryGridDelegate(context),
      itemBuilder: (context, index) {
        if (index >= provider.categoryList.length) {
          return const SizedBox.shrink();
        }

        final category = provider.categoryList[index];

        return InkWell(
          borderRadius: BorderRadius.circular(12),
          key: Key("push_btn"),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => CategoryDetails(categoryId: category.id),
              ),
            );
          },
          child: CategoryCardWidget(
            name: category.name,
            defaultCode: category.defaultCode ?? '',
            bytes: category.imageBytes,
            svg: category.imageSvg,
          ),
        );
      },
    );
  }
}
