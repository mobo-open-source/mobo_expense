import 'package:flutter/material.dart';

import 'app_shimmer.dart';

/// The shape of the placeholder to draw while a list loads.
enum ShimmerType { standard, simple, product, search, settings, profile, form }

/// Ready-made list skeletons.
///
/// Every variant is built from the primitives in [app_shimmer.dart], so colours
/// and animation timing stay identical across the app in both light and dark
/// mode.
class ListShimmer {
  const ListShimmer._();

  /// Standard list row: avatar, three text lines, trailing status + amount.
  static Widget buildListItemShimmer(BuildContext context) {
    return const ShimmerListItem(
      margin: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    );
  }

  /// Compact row mirroring a dense `ListTile`: a single title line with a
  /// small trailing slot, no card surface.
  static Widget buildSimpleListItemShimmer(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Expanded(child: ShimmerLine(width: 170, height: 14)),
          SizedBox(width: 16),
          ShimmerBox(
            height: 16,
            width: 16,
            borderRadius: BorderRadius.all(Radius.circular(4)),
          ),
        ],
      ),
    );
  }

  /// Product/expense row: thumbnail, three text lines, trailing price block.
  static Widget buildProductListItemShimmer(BuildContext context) {
    return ShimmerCard(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          const ShimmerBox(height: 56, width: 56),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                ShimmerLine(height: 17),
                SizedBox(height: 10),
                ShimmerLine(width: 140, height: 14),
                SizedBox(height: 8),
                ShimmerLine(width: 100, height: 12),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: const [
              ShimmerLine(width: 80, height: 16),
              SizedBox(height: 8),
              ShimmerLine(width: 60, height: 13),
            ],
          ),
        ],
      ),
    );
  }

  /// Search result row: small leading icon and two lines.
  static Widget buildSearchItemShimmer(BuildContext context) {
    return ShimmerCard(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          ShimmerBox(
            height: 38,
            width: 38,
            borderRadius: BorderRadius.circular(10),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                ShimmerLine(height: 14),
                SizedBox(height: 8),
                ShimmerLine(width: 150, height: 12),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Settings row: leading icon tile, label, trailing control.
  static Widget buildSettingsItemShimmer(BuildContext context) {
    return ShimmerCard(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      child: Row(
        children: [
          ShimmerBox(
            height: 36,
            width: 36,
            borderRadius: BorderRadius.circular(10),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                ShimmerLine(width: 130, height: 14),
                SizedBox(height: 7),
                ShimmerLine(width: 190, height: 11),
              ],
            ),
          ),
          const SizedBox(width: 12),
          ShimmerBox(
            height: 24,
            width: 44,
            borderRadius: BorderRadius.circular(12),
          ),
        ],
      ),
    );
  }

  /// Form field: label line above an input-sized block.
  static Widget buildFormFieldShimmer(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ShimmerLine(width: 110, height: 12),
          SizedBox(height: 10),
          ShimmerBox(height: 52),
        ],
      ),
    );
  }

  /// Profile detail body: centred 120px avatar, name line, section title,
  /// then label + input-sized field rows, using the screen's 20px padding.
  static Widget buildProfileShimmer(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Center(child: ShimmerCircle(size: 120)),
          const SizedBox(height: 10),
          const Center(child: ShimmerLine(width: 140, height: 15)),
          const SizedBox(height: 32),
          const ShimmerLine(width: 170, height: 18),
          const SizedBox(height: 20),
          ...List.generate(6, (index) {
            return Padding(
              padding: EdgeInsets.only(bottom: index == 5 ? 0 : 16),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ShimmerLine(width: 80, height: 13),
                  SizedBox(height: 8),
                  ShimmerBox(
                    height: 52,
                    borderRadius: BorderRadius.all(Radius.circular(12)),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  /// One placeholder row of the requested [type].
  static Widget buildItemShimmer(BuildContext context, ShimmerType type) {
    switch (type) {
      case ShimmerType.product:
        return buildProductListItemShimmer(context);
      case ShimmerType.simple:
        return buildSimpleListItemShimmer(context);
      case ShimmerType.search:
        return buildSearchItemShimmer(context);
      case ShimmerType.settings:
        return buildSettingsItemShimmer(context);
      case ShimmerType.profile:
        return buildProfileShimmer(context);
      case ShimmerType.form:
        return buildFormFieldShimmer(context);
      case ShimmerType.standard:
        return buildListItemShimmer(context);
    }
  }

  /// A non-scrolling run of [itemCount] placeholder rows.
  static Widget buildListShimmer(
    BuildContext context, {
    int itemCount = 8,
    ShimmerType type = ShimmerType.standard,
  }) {
    return AppShimmer(
      child: ListView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: itemCount,
        itemBuilder: (context, index) => buildItemShimmer(context, type),
      ),
    );
  }

  /// Placeholder for a grouped ("group by") list: a header row followed by its
  /// items, repeated [groupCount] times.
  static Widget buildGroupedListShimmer(
    BuildContext context, {
    int groupCount = 3,
    int itemsPerGroup = 3,
    ShimmerType type = ShimmerType.standard,
  }) {
    return Column(
      children: List.generate(groupCount, (groupIndex) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: AppShimmer(
                child: Row(
                  children: const [
                    ShimmerBox(height: 20, width: 20),
                    SizedBox(width: 12),
                    ShimmerLine(width: 150, height: 18),
                    Spacer(),
                    ShimmerLine(width: 30, height: 16),
                  ],
                ),
              ),
            ),
            ...List.generate(
              itemsPerGroup,
              (_) => buildItemShimmer(context, type),
            ),
            const SizedBox(height: 16),
          ],
        );
      }),
    );
  }
}
