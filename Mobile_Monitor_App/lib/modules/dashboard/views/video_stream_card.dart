import 'package:flutter/material.dart';
import 'package:flutter_mjpeg/flutter_mjpeg.dart';

class VideoStreamCard extends StatefulWidget {
  final String streamUrl;
  final bool isRunning;

  const VideoStreamCard({
    super.key,
    required this.streamUrl,
    this.isRunning = true,
  });

  @override
  State<VideoStreamCard> createState() => _VideoStreamCardState();
}

class _VideoStreamCardState extends State<VideoStreamCard> {
  bool _isStreamActive = true;
  bool _hasError = false;

  @override
  void didUpdateWidget(covariant VideoStreamCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.streamUrl != widget.streamUrl) {
      setState(() {
        _isStreamActive = true;
        _hasError = false;
      });
    }
  }

  void _retryStream() {
    setState(() {
      _hasError = false;
      _isStreamActive = true;
    });
  }

  void _toggleStream() {
    setState(() {
      _isStreamActive = !_isStreamActive;
      _hasError = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1F1F1F),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.withValues(alpha: 0.3), width: 1),
      ),
      clipBehavior: Clip.hardEdge,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Thanh tiêu đề của khung Camera
          Container(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
            color: Colors.black26,
            child: Row(
              children: [
                const Icon(Icons.videocam, color: Colors.blueAccent, size: 18),
                const SizedBox(width: 8),
                const Text(
                  'Live Camera (ESP32-CAM)',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: Colors.white,
                  ),
                ),
                const Spacer(),
                InkWell(
                  onTap: _toggleStream,
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Row(
                      children: [
                        Icon(
                          Icons.circle,
                          color: (_isStreamActive && !_hasError && widget.isRunning)
                              ? Colors.redAccent
                              : Colors.grey,
                          size: 8,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _isStreamActive ? 'LIVE' : 'TẮT',
                          style: TextStyle(
                            color: _isStreamActive ? Colors.redAccent : Colors.grey,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Khung phát video MJPEG trực tiếp
          AspectRatio(
            aspectRatio: 16 / 9,
            child: (widget.isRunning && _isStreamActive && !_hasError)
                ? Mjpeg(
                    isLive: true,
                    error: (context, error, stack) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted && !_hasError) {
                          setState(() {
                            _hasError = true;
                          });
                        }
                      });
                      return _buildErrorPlaceholder();
                    },
                    stream: widget.streamUrl,
                  )
                : _buildErrorPlaceholder(),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorPlaceholder() {
    return Container(
      color: const Color(0xFF14171D),
      padding: const EdgeInsets.all(16.0),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.videocam_off_outlined, color: Colors.grey, size: 36),
          const SizedBox(height: 8),
          Text(
            _hasError
                ? 'Không thể kết nối Camera (${widget.streamUrl})'
                : 'Camera đang tắt',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.grey, fontSize: 12),
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: _retryStream,
            icon: const Icon(Icons.refresh, size: 14),
            label: const Text('Thử kết nối lại', style: TextStyle(fontSize: 12)),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF232936),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
