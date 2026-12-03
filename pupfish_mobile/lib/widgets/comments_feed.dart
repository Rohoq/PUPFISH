import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import '../services/api_error.dart';
import '../theme/app_theme.dart';
import 'author_link.dart';

/// A real sliver, so only visible comments are built and pages load on demand.
class CommentsFeed extends StatefulWidget {
  const CommentsFeed({
    super.key,
    required this.loadPage,
    required this.onDelete,
    this.header,
    this.title = 'Komentarze',
  });
  final Future<Map<String, dynamic>> Function(int page, CancelToken token)
  loadPage;
  final ValueChanged<int> onDelete;
  final Widget? header;
  final String title;
  @override
  State<CommentsFeed> createState() => CommentsFeedState();
}

class CommentsFeedState extends State<CommentsFeed> {
  bool _hasMore = true;
  int? _total;
  CancelToken? _request;
  late final _paging = PagingController<int, Map<String, dynamic>>(
    getNextPageKey: (state) => !_hasMore ? null : (state.keys?.last ?? 0) + 1,
    fetchPage: (page) async {
      final token = _request = CancelToken();
      final data = await widget.loadPage(page, token);
      if (token.isCancelled) {
        throw const ApiException(
          'Żądanie zostało anulowane.',
          code: 'cancelled',
        );
      }
      _hasMore = data['next'] != null;
      _total = data['count'] is num ? (data['count'] as num).toInt() : null;
      final items = data['results'];
      if (items is! List) throw const FormatException('Invalid comments page');
      return items.map((item) {
        if (item is! Map<String, dynamic>) {
          throw const FormatException('Invalid comment');
        }
        return item;
      }).toList();
    },
  );

  void refresh() {
    _request?.cancel();
    _hasMore = true;
    _total = null;
    _paging.refresh();
  }

  void remove(int id) {
    // Deleting an item shifts page-number offsets on the server. Refetch the
    // loaded prefix if there are unseen pages, otherwise one item would be skipped.
    if (_hasMore) {
      refresh();
      return;
    }
    if (_total != null) _total = (_total! - 1).clamp(0, _total!);
    _paging.value = _paging.value.filterItems((item) => item['id'] != id);
  }

  @override
  void dispose() {
    _request?.cancel();
    _paging.dispose();
    super.dispose();
  }

  Widget _error(Object? error, VoidCallback retry) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 16),
    child: Column(
      children: [
        Text(
          apiErrorMessage(
            error ?? const ApiException('Nie udało się pobrać komentarzy.'),
          ),
          textAlign: TextAlign.center,
        ),
        TextButton(onPressed: retry, child: const Text('Spróbuj ponownie')),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => PagingListener(
    controller: _paging,
    builder: (context, state, fetchNextPage) => SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${widget.title}${_total == null ? '' : ' ($_total)'}',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: context.colors.text,
                ),
              ),
              const SizedBox(height: 12),
              if (widget.header != null) widget.header!,
            ],
          ),
        ),
        PagedSliverList<int, Map<String, dynamic>>(
          state: state,
          fetchNextPage: fetchNextPage,
          builderDelegate: PagedChildBuilderDelegate(
            invisibleItemsThreshold: 2,
            firstPageErrorIndicatorBuilder: (_) =>
                _error(state.error, fetchNextPage),
            newPageErrorIndicatorBuilder: (_) =>
                _error(state.error, fetchNextPage),
            noItemsFoundIndicatorBuilder: (_) => const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Brak komentarzy. Bądź pierwszy!'),
            ),
            itemBuilder: (context, item, index) => _CommentCard(
              comment: item,
              onDelete: () => widget.onDelete(item['id'] as int),
            ),
          ),
        ),
      ],
    ),
  );
}

class _CommentCard extends StatelessWidget {
  const _CommentCard({required this.comment, required this.onDelete});
  final Map<String, dynamic> comment;
  final VoidCallback onDelete;
  @override
  Widget build(BuildContext context) {
    final date = DateTime.tryParse(
      comment['created_at'] as String? ?? '',
    )?.toLocal();
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: AuthorLink(
                    userId: comment['user'] as int?,
                    username: comment['username'] as String? ?? 'Użytkownik',
                  ),
                ),
                if (date != null)
                  Text(
                    '${date.day}.${date.month}.${date.year}',
                    style: TextStyle(color: context.colors.muted, fontSize: 11),
                  ),
                if (comment['can_delete'] == true)
                  IconButton(
                    onPressed: onDelete,
                    tooltip: 'Usuń',
                    icon: const Icon(Icons.close, size: 16),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              comment['comment'] as String? ?? '',
              style: TextStyle(color: context.colors.text, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}

class CommentInput extends StatelessWidget {
  const CommentInput({
    super.key,
    required this.controller,
    required this.submitting,
    required this.onSubmit,
  });
  final TextEditingController controller;
  final bool submitting;
  final VoidCallback onSubmit;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              decoration: const InputDecoration(
                hintText: 'Napisz komentarz...',
              ),
              textInputAction: TextInputAction.send,
              onSubmitted: (_) {
                if (!submitting) onSubmit();
              },
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filled(
            onPressed: submitting ? null : onSubmit,
            icon: submitting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.send_rounded),
          ),
        ],
      ),
    ),
  );
}
