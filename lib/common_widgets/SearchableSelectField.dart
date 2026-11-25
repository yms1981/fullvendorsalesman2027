import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';

/// Campo tipo dropdown con búsqueda en bottom sheet.
class SearchableSelectField<T> extends StatelessWidget {
  final String label;
  final String hint;
  final IconData icon;
  final T? value;
  final List<T> items;
  final String Function(T) itemLabel;
  final Widget? Function(T)? itemLeading;
  final ValueChanged<T?> onChanged;
  final bool enabled;
  final String Function(T)? itemSearchText;

  const SearchableSelectField({
    super.key,
    required this.label,
    required this.hint,
    required this.icon,
    required this.value,
    required this.items,
    required this.itemLabel,
    required this.onChanged,
    this.itemLeading,
    this.enabled = true,
    this.itemSearchText,
  });

  Future<void> _openPicker(BuildContext context) async {
    if (!enabled) return;
    final selected = await showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return _SearchableSelectSheet<T>(
          title: label,
          items: items,
          itemLabel: itemLabel,
          itemLeading: itemLeading,
          itemSearchText: itemSearchText ?? itemLabel,
          current: value,
        );
      },
    );
    if (selected != null) {
      onChanged(selected);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasValue = value != null;
    final text = hasValue ? itemLabel(value as T) : '';
    final leading = hasValue ? itemLeading?.call(value as T) : null;

    return InkWell(
      onTap: enabled ? () => _openPicker(context) : null,
      borderRadius: BorderRadius.circular(4),
      child: InputDecorator(
        isEmpty: !hasValue,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          // Label siempre arriba: evita solapar label + hint en el centro.
          floatingLabelBehavior: FloatingLabelBehavior.always,
          border: const OutlineInputBorder(),
          prefixIcon: Icon(icon),
          suffixIcon: Icon(
            Icons.arrow_drop_down,
            color: enabled ? null : Colors.grey,
          ),
          enabled: enabled,
        ),
        child: Row(
          children: [
            if (leading != null) ...[
              leading,
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Text(
                // Solo el valor; el hint lo pinta InputDecoration.
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: enabled ? Colors.black87 : Colors.grey,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchableSelectSheet<T> extends StatefulWidget {
  final String title;
  final List<T> items;
  final String Function(T) itemLabel;
  final Widget? Function(T)? itemLeading;
  final String Function(T) itemSearchText;
  final T? current;

  const _SearchableSelectSheet({
    required this.title,
    required this.items,
    required this.itemLabel,
    required this.itemSearchText,
    this.itemLeading,
    this.current,
  });

  @override
  State<_SearchableSelectSheet<T>> createState() =>
      _SearchableSelectSheetState<T>();
}

class _SearchableSelectSheetState<T> extends State<_SearchableSelectSheet<T>> {
  final _controller = TextEditingController();
  late List<T> _filtered;

  @override
  void initState() {
    super.initState();
    _filtered = List<T>.from(widget.items);
    _controller.addListener(_applyFilter);
  }

  @override
  void dispose() {
    _controller.removeListener(_applyFilter);
    _controller.dispose();
    super.dispose();
  }

  void _applyFilter() {
    final q = _controller.text.trim().toLowerCase();
    setState(() {
      if (q.isEmpty) {
        _filtered = List<T>.from(widget.items);
      } else {
        _filtered = widget.items.where((item) {
          return widget.itemSearchText(item).toLowerCase().contains(q);
        }).toList();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.of(context).size.height * 0.75;
    return SizedBox(
      height: height,
      child: Column(
        children: [
          const SizedBox(height: 8),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey.shade300,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _controller,
              autofocus: true,
              decoration: InputDecoration(
                hintText: 'search'.tr(),
                prefixIcon: const Icon(Icons.search),
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _filtered.isEmpty
                ? Center(child: Text('no_results'.tr()))
                : ListView.separated(
                    itemCount: _filtered.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final item = _filtered[index];
                      final selected = widget.current != null &&
                          widget.current == item;
                      final leading = widget.itemLeading?.call(item);
                      return ListTile(
                        selected: selected,
                        leading: leading,
                        title: Text(widget.itemLabel(item)),
                        trailing: selected
                            ? const Icon(Icons.check, color: Colors.red)
                            : null,
                        onTap: () => Navigator.pop(context, item),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
