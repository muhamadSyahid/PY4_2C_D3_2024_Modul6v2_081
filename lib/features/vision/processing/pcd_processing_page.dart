import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'pcd_processor.dart';

class PcdProcessingPage extends StatefulWidget {
  final String imagePath;

  const PcdProcessingPage({
    super.key,
    required this.imagePath,
  });

  @override
  State<PcdProcessingPage> createState() => _PcdProcessingPageState();
}

class _PcdProcessingPageState extends State<PcdProcessingPage> {
  String? _error;
  bool _isLoading = true;
  bool _isApplyingFilter = false;
  Uint8List? _workingImage;
  Uint8List? _originalImage;
  Map<String, Uint8List> _toolPreviews = <String, Uint8List>{};
  String _selectedTool = 'none';
  _ImageDomain _currentDomain = _ImageDomain.spatial;
  double _gammaValue = 0.85;
  int _medianKernel = 3;

  @override
  void initState() {
    super.initState();
    _runProcessing();
  }

  Future<void> _runProcessing() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final result = await processPcdImage(widget.imagePath);
      if (!mounted) {
        return;
      }
      setState(() {
        _originalImage = result.original;
        _workingImage = result.original;
        _toolPreviews = <String, Uint8List>{
          'none': result.original,
          'contrast': result.contrastBrightness,
          'equalized': result.histogramEqualized,
          'gaussian': result.gaussianBlur,
          'sharpen': result.sharpen,
          'edge': result.edge,
          'binary': result.binaryThreshold,
          'median': result.median,
          'gamma': result.gamma,
          'fourier': result.fourier,
          'inverse-fourier': result.inverseFourier,
          'hull': result.convexHull,
        };
        _selectedTool = 'none';
        _currentDomain = _ImageDomain.spatial;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isLoading = false;
        _error = 'Failed to process image: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Filter Editor'),
        actions: [
          TextButton.icon(
            onPressed: _workingImage == null ? null : _resetToOriginal,
            icon: const Icon(Icons.restore),
            label: const Text('Reset'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 12),
            Text('Preparing filter previews...'),
          ],
        ),
      );
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.redAccent),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _runProcessing,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (_workingImage == null) {
      return const SizedBox.shrink();
    }

    final double textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final double bottomInset = MediaQuery.of(context).viewPadding.bottom;
    final bool compactNav = textScale > 1.1;
    final double navIconSize = compactNav ? 52 : 56;
    final double navLabelFontSize = compactNav ? 10 : 11;
    final double navTopPadding = compactNav ? 8 : 10;
    final double navBottomPadding = compactNav ? 4 : 6;
    final double bottomTrayHeight =
        (124 + ((textScale - 1).clamp(0.0, 1.0) * 24)).toDouble();

    return SafeArea(
      top: false,
      child: Column(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
              child: Column(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.memory(
                            _workingImage!,
                            fit: BoxFit.contain,
                            width: double.infinity,
                          ),
                          if (_isApplyingFilter)
                            Container(
                              color: Colors.black26,
                              child: const Center(
                                child: CircularProgressIndicator(),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _currentToolTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _currentToolSubtitle,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.black54),
                  ),
                  const SizedBox(height: 8),
                  _buildToolControls(),
                ],
              ),
            ),
          ),
          Container(
            height: bottomTrayHeight + bottomInset,
            padding: EdgeInsets.only(bottom: 12 + bottomInset),
            decoration: const BoxDecoration(
              color: Color(0xFF101010),
              borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
            ),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.fromLTRB(
                12,
                navTopPadding,
                12,
                navBottomPadding,
              ),
              itemBuilder: (context, index) {
                final item = _tools[index];
                final bool isActive = item.id == _selectedTool;
                return GestureDetector(
                  onTap: () {
                    setState(() {
                      _selectedTool = item.id;
                    });
                  },
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        width: navIconSize,
                        height: navIconSize,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color:
                                isActive ? Colors.orangeAccent : Colors.white24,
                            width: isActive ? 2.5 : 1,
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            color: const Color(0xFF1F1F1F),
                            alignment: Alignment.center,
                            child: Icon(
                              item.icon,
                              color: isActive
                                  ? Colors.orangeAccent
                                  : Colors.white70,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      SizedBox(
                        width: 74,
                        child: Text(
                          item.title,
                          textAlign: TextAlign.center,
                          softWrap: false,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: navLabelFontSize,
                            color:
                                isActive ? Colors.orangeAccent : Colors.white70,
                            fontWeight:
                                isActive ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemCount: _tools.length,
            ),
          ),
        ],
      ),
    );
  }

  String get _currentToolTitle {
    switch (_selectedTool) {
      case 'contrast':
        return 'Contrast + Brightness';
      case 'equalized':
        return 'Histogram Equalized';
      case 'gaussian':
        return 'Gaussian Blur';
      case 'sharpen':
        return 'Unsharp Sharpen';
      case 'edge':
        return 'Edge Detection';
      case 'binary':
        return 'Binary Threshold';
      case 'fourier':
        return 'Fourier Spectrum';
      case 'inverse-fourier':
        return 'Inverse Fourier';
      case 'hull':
        return 'Convex Hull';
      case 'gamma':
        return 'Gamma Filter';
      case 'median':
        return 'Median Filter';
      default:
        return 'Original / Current Image';
    }
  }

  String get _currentToolSubtitle {
    switch (_selectedTool) {
      case 'fourier':
      case 'inverse-fourier':
        return 'Frequency-domain output can be selected and applied.';
      case 'gamma':
        return 'Set gamma value, then press Apply to update the center image.';
      case 'median':
        return 'Set median kernel, then press Apply to update the center image.';
      default:
        return _canApplySelectedTool
            ? 'Apply will update the center image with this selected filter.'
            : 'Spatial filters are blocked on frequency-domain image. Reset first.';
    }
  }

  Widget _buildToolControls() {
    if (_selectedTool == 'gamma') {
      return _buildGammaControl();
    }
    if (_selectedTool == 'median') {
      return _buildMedianControl();
    }

    if (_selectedTool == 'none') {
      return const SizedBox(
        height: 36,
        child: Center(
          child: Text(
            'Choose a filter below to apply on center image.',
            style: TextStyle(color: Colors.black54),
          ),
        ),
      );
    }

    return SizedBox(
      height: 44,
      child: Align(
        alignment: Alignment.centerRight,
        child: FilledButton(
          onPressed: (!_isApplyingFilter && _canApplySelectedTool)
              ? _applyPreset
              : null,
          child: const Text('Apply'),
        ),
      ),
    );
  }

  Widget _buildGammaControl() {
    return Row(
      children: [
        Expanded(
          child: Slider(
            value: _gammaValue,
            min: 0.2,
            max: 2.5,
            divisions: 46,
            label: _gammaValue.toStringAsFixed(2),
            onChanged: (v) {
              setState(() {
                _gammaValue = v;
              });
            },
          ),
        ),
        const SizedBox(width: 8),
        FilledButton(
          onPressed: (!_isApplyingFilter && _canApplySelectedTool)
              ? _applyGamma
              : null,
          child: const Text('Apply'),
        ),
      ],
    );
  }

  Widget _buildMedianControl() {
    return Row(
      children: [
        Expanded(
          child: Slider(
            value: ((_medianKernel - 3) ~/ 2).toDouble(),
            min: 0,
            max: 2,
            divisions: 2,
            label: '${_medianKernel}x$_medianKernel',
            onChanged: (v) {
              setState(() {
                _medianKernel = 3 + (v.round() * 2);
              });
            },
          ),
        ),
        const SizedBox(width: 8),
        FilledButton(
          onPressed: (!_isApplyingFilter && _canApplySelectedTool)
              ? _applyMedian
              : null,
          child: const Text('Apply'),
        ),
      ],
    );
  }

  bool get _canApplySelectedTool {
    if (_selectedTool == 'none') {
      return false;
    }
    if (_currentDomain == _ImageDomain.frequency &&
        !_isFrequencyTool(_selectedTool)) {
      return false;
    }
    return true;
  }

  bool _isFrequencyTool(String toolId) {
    return toolId == 'fourier' || toolId == 'inverse-fourier';
  }

  Future<void> _applyPreset() async {
    final Uint8List? preset = _toolPreviews[_selectedTool];
    if (preset == null || !_canApplySelectedTool) {
      return;
    }

    setState(() {
      _workingImage = preset;
      _currentDomain = _isFrequencyTool(_selectedTool)
          ? _ImageDomain.frequency
          : _ImageDomain.spatial;
    });
  }

  Future<void> _applyGamma() async {
    final Uint8List? source = _workingImage;
    if (source == null) {
      return;
    }

    setState(() {
      _isApplyingFilter = true;
    });
    try {
      final Uint8List next = applyGammaToEncodedImage(
        source,
        gamma: _gammaValue,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _workingImage = next;
        _currentDomain = _ImageDomain.spatial;
      });
    } catch (e) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to apply gamma: $e')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isApplyingFilter = false;
        });
      }
    }
  }

  Future<void> _applyMedian() async {
    final Uint8List? source = _workingImage;
    if (source == null) {
      return;
    }

    setState(() {
      _isApplyingFilter = true;
    });
    try {
      final Uint8List next = applyMedianToEncodedImage(
        source,
        kernelSize: _medianKernel,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _workingImage = next;
        _currentDomain = _ImageDomain.spatial;
      });
    } catch (e) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to apply median: $e')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isApplyingFilter = false;
        });
      }
    }
  }

  void _resetToOriginal() {
    final Uint8List? original = _originalImage;
    if (original == null) {
      return;
    }
    setState(() {
      _workingImage = original;
      _selectedTool = 'none';
      _currentDomain = _ImageDomain.spatial;
      _gammaValue = 0.85;
      _medianKernel = 3;
    });
  }
}

enum _ImageDomain {
  spatial,
  frequency,
}

class _FilterTool {
  final String id;
  final String title;
  final IconData icon;

  const _FilterTool({
    required this.id,
    required this.title,
    required this.icon,
  });
}

const List<_FilterTool> _tools = <_FilterTool>[
  _FilterTool(id: 'none', title: 'Original', icon: Icons.image_outlined),
  _FilterTool(id: 'contrast', title: 'Contrast', icon: Icons.tune),
  _FilterTool(id: 'equalized', title: 'Equalize', icon: Icons.equalizer),
  _FilterTool(id: 'gaussian', title: 'Gaussian', icon: Icons.blur_circular),
  _FilterTool(id: 'sharpen', title: 'Sharpen', icon: Icons.auto_fix_high),
  _FilterTool(id: 'edge', title: 'Edge', icon: Icons.show_chart),
  _FilterTool(id: 'binary', title: 'Binary', icon: Icons.filter_b_and_w),
  _FilterTool(id: 'gamma', title: 'Gamma', icon: Icons.tonality_outlined),
  _FilterTool(id: 'median', title: 'Median', icon: Icons.blur_on_outlined),
  _FilterTool(id: 'fourier', title: 'Fourier', icon: Icons.multiline_chart),
  _FilterTool(
    id: 'inverse-fourier',
    title: 'Inverse FT',
    icon: Icons.compare_arrows,
  ),
  _FilterTool(id: 'hull', title: 'Hull', icon: Icons.polyline),
];
