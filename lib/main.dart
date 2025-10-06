import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:http/http.dart' as http;
import 'package:video_player/video_player.dart';

// Toggle for debug logs
const bool debugMode = true;
void logDebug(String message) {
  if (debugMode) print(message);
}

const String serverBase = 'https://magic.home.jonrick.com';

void main() {
  runApp(const MagicVaultApp());
}

class MagicVaultApp extends StatelessWidget {
  const MagicVaultApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Magic Vault',
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: Colors.black,
      ),
      home: const VideoListPage(),
    );
  }
}

class VideoListPage extends StatefulWidget {
  const VideoListPage({super.key});

  @override
  State<VideoListPage> createState() => _VideoListPageState();
}

class _VideoListPageState extends State<VideoListPage> {
  List<dynamic> videos = [];
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    fetchVideos();
  }

  Future<void> fetchVideos() async {
    const String apiUrl = '$serverBase/api/v1/media/';
    logDebug('Fetching video list from $apiUrl');
    try {
      final response = await http.get(Uri.parse(apiUrl));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        setState(() {
          videos = data['results'] as List<dynamic>;
          isLoading = false;
        });
        logDebug('Fetched ${videos.length} videos');
      } else {
        logDebug('Failed to load videos: ${response.statusCode}');
        setState(() => isLoading = false);
      }
    } catch (e) {
      logDebug('Error fetching videos: $e');
      setState(() => isLoading = false);
    }
  }

  String fixUrl(String? url) {
    if (url == null) return '';
    if (url.startsWith('http')) return url;
    return '$serverBase$url';
  }

  String getThumbnailUrl(Map video) {
    final possible = <String?>[
      video['thumbnail_url'] as String?,
      video['thumbnail'] as String?,
      video['poster_url'] as String?,
      video['author_thumbnail'] as String?,
    ];
    for (final p in possible) {
      if (p != null && p.isNotEmpty) return fixUrl(p);
    }
    return '';
  }

  Future<String> getVideoMp4Url(String apiUrl) async {
    logDebug('Fetching MP4 URL from API: $apiUrl');
    try {
      final response = await http.get(Uri.parse(apiUrl));
      if (response.statusCode == 200) {
        final videoData = json.decode(response.body) as Map<String, dynamic>;
        final encodings = videoData['encodings_info'] as Map<dynamic, dynamic>?;
        if (encodings != null) {
          final original = encodings['0-original'];
          if (original != null &&
              original['h264'] != null &&
              original['h264']['url'] != null) {
            return fixUrl(original['h264']['url'] as String);
          }
          final preferredRes = [
            '2160',
            '1440',
            '1080',
            '720',
            '480',
            '360',
            '240',
            '144'
          ];
          for (final r in preferredRes) {
            if (encodings.containsKey(r) && encodings[r] != null) {
              final enc = encodings[r];
              if (enc['h264'] != null && enc['h264']['url'] != null) {
                return fixUrl(enc['h264']['url'] as String);
              }
            }
          }
        }
      }
    } catch (e) {
      logDebug('Error fetching video mp4 URL: $e');
    }
    return '';
  }

  Future<Uint8List?> fetchThumbnailBytes(String url) async {
    try {
      final response = await http.get(Uri.parse(url));
      if (response.statusCode == 200) return response.bodyBytes;
    } catch (e) {
      logDebug('Thumbnail fetch failed for $url: $e');
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    const double scale = 1.5;
    final double titleFontSize = 12 * scale;

    return Scaffold(
      appBar: AppBar(title: const Text('Magic Vault')),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              itemCount: videos.length,
              itemBuilder: (context, index) {
                final video = videos[index] as Map<String, dynamic>;
                final thumbnailUrl = getThumbnailUrl(video);
                final title = (video['title'] as String?) ?? 'Untitled';
                final apiUrl = (video['api_url'] as String?) ?? '';
                final heroTag = 'videoHero_$index';

                return GestureDetector(
                  onTap: () async {
                    if (apiUrl.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                          content: Text('No api_url for this item')));
                      return;
                    }
                    final mp4Url = await getVideoMp4Url(apiUrl);
                    if (mp4Url.isNotEmpty) {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => VideoPlayerPage(
                              videoUrl: mp4Url, title: title, heroTag: heroTag),
                        ),
                      );
                    } else {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                          content: Text('Unable to find playable MP4')));
                    }
                  },
                  child: Container(
                    margin: EdgeInsets.symmetric(
                        horizontal: 16 * scale, vertical: 12 * scale),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AspectRatio(
                          aspectRatio: 16 / 9,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Hero(
                              tag: heroTag,
                              child: FutureBuilder<Uint8List?>(
                                future: fetchThumbnailBytes(thumbnailUrl),
                                builder: (context, snapshot) {
                                  if (snapshot.connectionState ==
                                      ConnectionState.waiting) {
                                    return Container(
                                      color: Colors.grey.shade900,
                                      child: const Center(
                                          child: CircularProgressIndicator()),
                                    );
                                  } else if (snapshot.hasData &&
                                      snapshot.data != null) {
                                    return Image.memory(
                                      snapshot.data!,
                                      fit: BoxFit.cover,
                                    );
                                  } else {
                                    return Container(
                                      color: Colors.grey.shade900,
                                      child: const Icon(Icons.broken_image,
                                          color: Colors.white54, size: 48),
                                    );
                                  }
                                },
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          title,
                          style: TextStyle(
                              fontSize: titleFontSize,
                              fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class VideoPlayerPage extends StatefulWidget {
  final String videoUrl;
  final String title;
  final String heroTag;

  const VideoPlayerPage(
      {super.key,
      required this.videoUrl,
      required this.title,
      required this.heroTag});

  @override
  State<VideoPlayerPage> createState() => _VideoPlayerPageState();
}

class _VideoPlayerPageState extends State<VideoPlayerPage>
    with SingleTickerProviderStateMixin {
  late VideoPlayerController _controller;
  bool _initialized = false;

  late AnimationController _overlayAnimController;
  late Animation<double> _overlayAnimation;
  bool _overlayVisible = true;
  Timer? _overlayTimer;

  @override
  void initState() {
    super.initState();

    _controller = VideoPlayerController.network(widget.videoUrl)
      ..initialize().then((_) {
        setState(() => _initialized = true);
        _controller.play();
        _startOverlayTimer();
      });
    _controller.setLooping(false);

    _overlayAnimController = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 250));
    _overlayAnimation = CurvedAnimation(
        parent: _overlayAnimController, curve: Curves.easeInOut);
    _overlayAnimController.forward();
  }

  void _startOverlayTimer() {
    _overlayTimer?.cancel();
    _overlayTimer = Timer(const Duration(seconds: 3), _hideOverlay);
  }

  void _hideOverlay() {
    if (!_overlayVisible) return;
    _overlayAnimController.reverse();
    _overlayVisible = false;
  }

  void _showOverlay() {
    if (_overlayVisible) return;
    _overlayAnimController.forward();
    _overlayVisible = true;
    _startOverlayTimer();
  }

  void _toggleOverlay() {
    _overlayVisible ? _hideOverlay() : _showOverlay();
  }

  void _seekRelative(int seconds) {
    if (!_initialized) return;
    final current = _controller.value.position;
    final duration = _controller.value.duration;
    Duration newPos = current + Duration(seconds: seconds);
    if (newPos < Duration.zero) newPos = Duration.zero;
    if (newPos > duration) newPos = duration;
    _controller.seekTo(newPos);
    _showOverlay();
  }

  @override
  void dispose() {
    _overlayTimer?.cancel();
    _overlayAnimController.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Detect orientation
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(title: Text(widget.title)),
      body: Center(
        child: _initialized
            ? GestureDetector(
                onTap: _toggleOverlay,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Hero(
                      tag: widget.heroTag,
                      child: Container(
                        color: Colors.black,
                        width: double.infinity,
                        height: double.infinity,
                        child: FittedBox(
                          fit: isLandscape ? BoxFit.contain : BoxFit.contain,
                          child: SizedBox(
                            width: _controller.value.size.width,
                            height: _controller.value.size.height,
                            child: VideoPlayer(_controller),
                          ),
                        ),
                      ),
                    ),
                    FadeTransition(
                      opacity: _overlayAnimation,
                      child: Container(
                        color: Colors.black38,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            IconButton(
                              iconSize: 32,
                              color: Colors.white,
                              icon: Icon(_controller.value.isPlaying
                                  ? Icons.pause
                                  : Icons.play_arrow),
                              onPressed: () {
                                setState(() {
                                  _controller.value.isPlaying
                                      ? _controller.pause()
                                      : _controller.play();
                                });
                                _showOverlay();
                              },
                            ),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 16.0),
                              child: VideoProgressIndicator(
                                _controller,
                                allowScrubbing: true,
                                colors: const VideoProgressColors(
                                  playedColor: Colors.purple,
                                  bufferedColor: Colors.white38,
                                  backgroundColor: Colors.white24,
                                ),
                                padding:
                                    const EdgeInsets.symmetric(vertical: 8.0),
                              ),
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.replay_10),
                                  color: Colors.white,
                                  onPressed: () => _seekRelative(-10),
                                  iconSize: 32,
                                ),
                                IconButton(
                                  icon: const Icon(Icons.forward_10),
                                  color: Colors.white,
                                  onPressed: () => _seekRelative(10),
                                  iconSize: 32,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              )
            : const CircularProgressIndicator(),
      ),
    );
  }
}
