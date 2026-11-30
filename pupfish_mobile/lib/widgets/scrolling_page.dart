import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';
import 'space_widgets.dart';

/// A single viewport lets the toolbar, heading and content scroll together.
class ScrollingPage extends StatelessWidget {
  const ScrollingPage({
    super.key,
    this.title,
    this.actions,
    this.children,
    this.slivers,
    this.controller,
    this.padding = const EdgeInsets.fromLTRB(20, 28, 20, 28),
  }) : assert((children == null) != (slivers == null));

  final String? title;
  final List<Widget>? actions;
  final List<Widget>? children;
  final List<Widget>? slivers;
  final ScrollController? controller;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value:
        Theme.of(context).appBarTheme.systemOverlayStyle ??
        SystemUiOverlayStyle.dark,
    child: SafeArea(
      bottom: false,
      child: CustomScrollView(
        controller: controller,
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          SliverAppBar(
            primary: false,
            pinned: false,
            floating: false,
            automaticallyImplyLeading: title != null,
            toolbarHeight: title == null ? 76 : kToolbarHeight,
            titleSpacing: title == null ? 20 : null,
            backgroundColor: title == null ? context.colors.navigation : null,
            shape: title == null
                ? Border(bottom: BorderSide(color: context.colors.border))
                : null,
            title: title == null
                ? const BrandMark()
                : Text(title!, maxLines: 1, overflow: TextOverflow.ellipsis),
            actions:
                actions ??
                (title == null
                    ? SpaceAppBar.actionsFor(context)
                    : const [ThemeToggleButton(), SizedBox(width: 12)]),
          ),
          if (children != null)
            SliverPadding(
              padding: padding,
              sliver: SliverList.list(children: children!),
            )
          else
            ...slivers!,
        ],
      ),
    ),
  );
}
