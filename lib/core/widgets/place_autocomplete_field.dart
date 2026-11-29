import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../services/places_service.dart';
import '../theme/app_theme.dart';

/// A text field with debounced Google Places autocomplete.
///
/// Shows predictions inline below the field plus the "Powered by Google"
/// attribution required by the Places terms whenever predictions are visible
/// without a map.
///
/// No location permission is requested: results come from the typed query.
class PlaceAutocompleteField extends StatefulWidget {
  const PlaceAutocompleteField({
    super.key,
    required this.controller,
    required this.labelText,
    this.hintText,
    this.prefixIcon,
    this.regionCode = 'GH',
    this.onPlaceSelected,
    this.service,
  });

  final TextEditingController controller;
  final String labelText;
  final String? hintText;
  final IconData? prefixIcon;

  /// ISO-3166-1 alpha-2 country code used to bias results.
  final String regionCode;

  /// Called with resolved coordinates once a prediction is chosen.
  final ValueChanged<PlaceDetails>? onPlaceSelected;

  /// Injectable for tests; defaults to the environment-configured service.
  final PlacesService? service;

  @override
  State<PlaceAutocompleteField> createState() => _PlaceAutocompleteFieldState();
}

class _PlaceAutocompleteFieldState extends State<PlaceAutocompleteField> {
  static const _debounceDelay = Duration(milliseconds: 350);
  static const _uuid = Uuid();

  late final PlacesService _service;
  late final bool _ownsService;

  final _focusNode = FocusNode();
  Timer? _debounce;
  String _sessionToken = _uuid.v4();

  List<PlaceSuggestion> _suggestions = const [];
  bool _isLoading = false;
  bool _showOverlay = false;

  @override
  void initState() {
    super.initState();
    _ownsService = widget.service == null;
    _service = widget.service ?? PlacesService.fromEnvironment();
    _focusNode.addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _focusNode.removeListener(_onFocusChanged);
    _focusNode.dispose();
    if (_ownsService) _service.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (!_focusNode.hasFocus && _showOverlay) {
      // Delay so a tap on a suggestion registers before the list closes.
      Future<void>.delayed(const Duration(milliseconds: 150), () {
        if (mounted) setState(() => _showOverlay = false);
      });
    }
  }

  void _onChanged(String query) {
    _debounce?.cancel();

    if (query.trim().isEmpty) {
      setState(() {
        _suggestions = const [];
        _showOverlay = false;
        _isLoading = false;
      });
      return;
    }

    _debounce = Timer(_debounceDelay, () => _fetch(query));
  }

  Future<void> _fetch(String query) async {
    if (!mounted) return;
    setState(() => _isLoading = true);

    try {
      final results = await _service.fetchSuggestions(
        query,
        _sessionToken,
        regionCode: widget.regionCode,
      );
      if (!mounted) return;
      setState(() {
        _suggestions = results;
        _showOverlay = results.isNotEmpty;
      });
    } on PlacesException catch (e) {
      if (!mounted) return;
      debugPrint('Places autocomplete: $e');
      setState(() {
        _suggestions = const [];
        _showOverlay = false;
      });
    } catch (e) {
      if (!mounted) return;
      debugPrint('Places autocomplete unexpected error: $e');
      setState(() {
        _suggestions = const [];
        _showOverlay = false;
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _select(PlaceSuggestion suggestion) async {
    _debounce?.cancel();
    setState(() {
      _showOverlay = false;
      _suggestions = const [];
      _isLoading = true;
    });

    widget.controller.text = suggestion.description;
    _focusNode.unfocus();

    try {
      final details = await _service.fetchPlaceDetails(
        suggestion.placeId,
        _sessionToken,
      );
      // Close the billing session regardless of outcome.
      _sessionToken = _uuid.v4();
      if (!mounted) return;
      if (details != null) widget.onPlaceSelected?.call(details);
    } on PlacesException catch (e) {
      debugPrint('Places details: $e');
    } catch (e) {
      debugPrint('Places details unexpected error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: widget.controller,
          focusNode: _focusNode,
          onChanged: _onChanged,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            labelText: widget.labelText,
            hintText: widget.hintText,
            prefixIcon: widget.prefixIcon == null
                ? null
                : Icon(widget.prefixIcon),
            suffixIcon: _isLoading
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : null,
          ),
        ),
        if (_showOverlay) _buildSuggestions(),
      ],
    );
  }

  Widget _buildSuggestions() {
    return Container(
      margin: const EdgeInsets.only(top: 4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220),
            child: ListView.separated(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              itemCount: _suggestions.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final item = _suggestions[index];
                return ListTile(
                  dense: true,
                  leading: const Icon(Icons.location_on_outlined, size: 20),
                  title: Text(
                    item.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => _select(item),
                );
              },
            ),
          ),
          // Required attribution when predictions are shown without a map.
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'Powered by Google',
              style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}
