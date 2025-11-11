import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:tryon/screen/overlay_painter.dart';

import '../model/galsses_model.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  CameraController? _controller;
  Future<void>? _initializeControllerFuture;
  final FaceDetector _faceDetector = FaceDetector(
    options: FaceDetectorOptions(
      enableClassification: true,
      enableLandmarks: true,
      enableTracking: true,
      performanceMode: FaceDetectorMode.fast,
      minFaceSize: 0.1, // Lower minimum face size
    ),
  );

  bool _isDetecting = false;
  List<Face> _faces = [];
  List<CameraDescription> cameras = [];
  int _selectedCameraIndex = 0;

  List<GlassModel> _glassesOptions = [];
  int _selectedGlassesIndex = 0;
  bool _showGlassesSelector = false;

  Map<String, ui.Image> _glassesImages = {};
  bool _imagesLoaded = false;

  @override
  void initState() {
    super.initState();
    _initGlassesOptions();
    _loadGlassesImages();
    _initializeApp();
  }

  Future<void> _initializeApp() async {
    await _requestPermissions();
    await _initializeCameras();
  }

  void _initGlassesOptions() {
    _glassesOptions = [
      GlassModel(
        name: "Frame 1",
        imagePath: "assets/image.png",
        widthFactor: 2.2, // Adjusted for better fit
        heightFactor: 1.0,
      ),
      GlassModel(
        name: "Frame 2",
        imagePath: "assets/image2.png",
        widthFactor: 2.2,
        heightFactor: 1.0,
      ),
      GlassModel(
        name: "Frame 3",
        imagePath: "assets/image3.png",
        widthFactor: 2.2,
        heightFactor: 1.0,
      ),
      GlassModel(
        name: "Frame 4",
        imagePath: "assets/image4.png",
        widthFactor: 2.2,
        heightFactor: 1.0,
      ),
      GlassModel(
        name: "Frame 5",
        imagePath: "assets/image5.png",
        widthFactor: 2.2,
        heightFactor: 1.0,
      ),
    ];
  }

  Future<void> _loadGlassesImages() async {
    try {
      for (GlassModel glasses in _glassesOptions) {
        if (glasses.imagePath.isNotEmpty) {
          final ByteData data = await rootBundle.load(glasses.imagePath);
          final Uint8List bytes = data.buffer.asUint8List();
          final ui.Codec codec = await ui.instantiateImageCodec(bytes);
          final ui.FrameInfo frameInfo = await codec.getNextFrame();
          final ui.Image image = frameInfo.image;

          _glassesImages[glasses.imagePath] = image;
          print("✅ Loaded image: ${glasses.imagePath} - ${image.width}x${image.height}");
        }
      }
      setState(() {
        _imagesLoaded = true;
      });
    } catch (e) {
      print("❌ Error loading glasses images: $e");
    }
  }

  Future<void> _requestPermissions() async {
    final status = await Permission.camera.request();
    if (status != PermissionStatus.granted) {
      print("❌ Camera Permission Denied");
    } else {
      print("✅ Camera Permission Granted");
    }
  }

  Future<void> _initializeCameras() async {
    try {
      print("🔄 Initializing cameras...");
      cameras = await availableCameras();

      if (cameras.isEmpty) {
        print("❌ No Cameras Found");
        return;
      }

      print("📷 Available cameras: ${cameras.length}");
      for (var camera in cameras) {
        print("  - ${camera.name} (${camera.lensDirection})");
      }

      // Prefer front camera
      _selectedCameraIndex = cameras.indexWhere(
            (camera) => camera.lensDirection == CameraLensDirection.front,
      );

      if (_selectedCameraIndex == -1) {
        _selectedCameraIndex = 0;
        print("⚠️ No front camera found, using: ${cameras[0].name}");
      } else {
        print("✅ Using front camera: ${cameras[_selectedCameraIndex].name}");
      }

      await _initializeCamera(cameras[_selectedCameraIndex]);
    } catch (e) {
      print("❌ Error initializing cameras: $e");
    }
  }

  Future<void> _initializeCamera(CameraDescription cameraDescription) async {
    try {
      // Try higher resolution first
      final controller = CameraController(
        cameraDescription,
        ResolutionPreset.high, // Changed to high for better face detection
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.yuv420,
      );

      _controller = controller;

      _initializeControllerFuture = controller.initialize().then((_) {
        if (!mounted) return;
        print("✅ Camera initialized successfully");
        print("📐 Preview size: ${controller.value.previewSize}");
        setState(() {
          _startFaceDetection();
        });
      }).catchError((error) {
        print("❌ Camera initialization error: $error");
        // Fallback to medium resolution if high fails
        _initializeCameraWithFallback(cameraDescription);
      });
    } catch (e) {
      print("❌ Error creating camera controller: $e");
    }
  }

  Future<void> _initializeCameraWithFallback(CameraDescription cameraDescription) async {
    try {
      final controller = CameraController(
        cameraDescription,
        ResolutionPreset.medium, // Fallback to medium
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.yuv420,
      );

      _controller = controller;

      _initializeControllerFuture = controller.initialize().then((_) {
        if (!mounted) return;
        print("✅ Camera initialized with fallback successfully");
        print("📐 Preview size: ${controller.value.previewSize}");
        setState(() {
          _startFaceDetection();
        });
      });
    } catch (e) {
      print("❌ Fallback camera initialization also failed: $e");
    }
  }

  void _toggleCamera() async {
    if (cameras.isEmpty || cameras.length < 2) {
      print("❌ Cannot toggle camera - only ${cameras.length} available");
      return;
    }

    if (_controller != null && _controller!.value.isStreamingImages) {
      await _controller!.stopImageStream();
    }

    _selectedCameraIndex = (_selectedCameraIndex + 1) % cameras.length;

    setState(() {
      _faces = [];
    });

    await _initializeCamera(cameras[_selectedCameraIndex]);
  }

  void _startFaceDetection() {
    if (_controller == null || !_controller!.value.isInitialized) {
      print("❌ Camera not ready for face detection");
      return;
    }

    print("🔄 Starting face detection...");

    _controller!.startImageStream((CameraImage image) async {
      if (_isDetecting) return;

      _isDetecting = true;

      try {
        final inputImage = _convertCameraImageToInputImage(image);
        if (inputImage == null) {
          _isDetecting = false;
          return;
        }

        final List<Face> faces = await _faceDetector.processImage(inputImage);

        // Debug information
        if (faces.isNotEmpty) {
          print("✅ Detected ${faces.length} face(s)");
          for (var face in faces) {
            final leftEye = face.landmarks[FaceLandmarkType.leftEye];
            final rightEye = face.landmarks[FaceLandmarkType.rightEye];
            final nose = face.landmarks[FaceLandmarkType.noseBase];
            print("   - Face bounds: ${face.boundingBox}");
            print("   - Landmarks - leftEye: ${leftEye != null}, rightEye: ${rightEye != null}, nose: ${nose != null}");
          }
        } else {
          print("❌ No faces detected in this frame");
        }

        if (mounted) {
          setState(() {
            _faces = faces;
          });
        }
      } catch (e) {
        print("❌ Face detection error: $e");
      } finally {
        _isDetecting = false;
      }
    });
  }

  InputImage? _convertCameraImageToInputImage(CameraImage image) {
    if (_controller == null) {
      return null;
    }

    try {
      // Get the rotation
      final rotation = _getRotation();

      // Get the image format
      final format = _getInputImageFormat(image);

      // Create metadata
      final inputImageMetadata = InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: image.planes.first.bytesPerRow,
      );

      // Convert based on format
      if (format == InputImageFormat.nv21) {
        return InputImage.fromBytes(
          bytes: _concatenateYUV420Planes(image.planes),
          metadata: inputImageMetadata,
        );
      } else if (format == InputImageFormat.bgra8888) {
        return InputImage.fromBytes(
          bytes: image.planes.first.bytes,
          metadata: inputImageMetadata,
        );
      } else {
        print("❌ Unsupported image format: $format");
        return null;
      }
    } catch (e) {
      print("❌ Error converting camera image: $e");
      return null;
    }
  }

  InputImageRotation _getRotation() {
    if (_controller == null) return InputImageRotation.rotation0deg;

    final sensorOrientation = _controller!.description.sensorOrientation;
    print("📱 Sensor orientation: $sensorOrientation");

    switch (sensorOrientation) {
      case 90:
        return InputImageRotation.rotation90deg;
      case 180:
        return InputImageRotation.rotation180deg;
      case 270:
        return InputImageRotation.rotation270deg;
      default:
        return InputImageRotation.rotation0deg;
    }
  }

  InputImageFormat _getInputImageFormat(CameraImage image) {
    if (Platform.isAndroid) {
      return InputImageFormat.nv21;
    } else if (Platform.isIOS) {
      return InputImageFormat.bgra8888;
    }
    return InputImageFormat.nv21;
  }

  Uint8List _concatenateYUV420Planes(List<Plane> planes) {
    final WriteBuffer allBytes = WriteBuffer();

    // Y plane
    allBytes.putUint8List(planes[0].bytes);

    // U and V planes interleaved for NV21
    final uvPlane = planes[1];
    final vuPlane = planes[2];

    // For NV21 format, we need to interleave U and V
    for (int i = 0; i < uvPlane.bytes.length; i++) {
      allBytes.putUint8(vuPlane.bytes[i]); // V
      allBytes.putUint8(uvPlane.bytes[i]); // U
    }

    return allBytes.done().buffer.asUint8List();
  }

  void _toggleGlassesSelector() {
    setState(() {
      _showGlassesSelector = !_showGlassesSelector;
    });
  }

  void _selectGlasses(int index) {
    setState(() {
      _selectedGlassesIndex = index;
      _showGlassesSelector = false;
    });
    print("👓 Selected glasses: ${_glassesOptions[index].name}");
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text("Glass Try-On"),
        backgroundColor: Colors.blue,
        actions: [
          if (cameras.length > 1)
            IconButton(
              onPressed: _toggleCamera,
              icon: Icon(Icons.switch_camera),
              tooltip: "Switch Camera",
            ),
          IconButton(
            onPressed: _toggleGlassesSelector,
            icon: Icon(Icons.visibility),
            tooltip: "Select Glasses",
          ),
        ],
      ),
      body: Stack(
        children: [
          _buildCameraView(),
          if (_showGlassesSelector) _buildGlassesSelector(),
        ],
      ),
    );
  }

  Widget _buildCameraView() {
    if (!_imagesLoaded) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 20),
            Text("Loading glasses frames..."),
          ],
        ),
      );
    }

    if (_initializeControllerFuture == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.camera, size: 64, color: Colors.grey),
            SizedBox(height: 20),
            Text("No Camera Available"),
          ],
        ),
      );
    }

    return FutureBuilder<void>(
      future: _initializeControllerFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.done) {
          if (_controller != null && _controller!.value.isInitialized) {
            final previewSize = _controller!.value.previewSize;
            print("🎥 Camera preview ready: ${previewSize?.width}x${previewSize?.height}");

            return Stack(
              fit: StackFit.expand,
              children: [
                CameraPreview(_controller!),

                // Face overlay
                CustomPaint(
                  painter: ImageGlassesOverlayPainter(
                    faces: _faces,
                    imageSize: Size(
                      previewSize!.width,
                      previewSize.height,
                    ),
                    cameraLensDirection: _controller!.description.lensDirection,
                    glasses: _glassesOptions[_selectedGlassesIndex],
                    glassesImage: _glassesImages[_glassesOptions[_selectedGlassesIndex].imagePath],
                  ),
                ),

                // Debug information
                Positioned(
                  top: 20,
                  left: 20,
                  child: Container(
                    padding: EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _faces.isEmpty ? Icons.face_retouching_off : Icons.face_retouching_natural,
                          color: _faces.isEmpty ? Colors.orange : Colors.green,
                          size: 20,
                        ),
                        SizedBox(width: 8),
                        Text(
                          "Faces: ${_faces.length}",
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Current glasses info
                Positioned(
                  bottom: 20,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Container(
                      padding: EdgeInsets.symmetric(vertical: 8, horizontal: 16),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        "${_glassesOptions[_selectedGlassesIndex].name}",
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),

                // Help text
                if (_faces.isEmpty)
                  Positioned(
                    top: MediaQuery.of(context).size.height * 0.3,
                    left: 0,
                    right: 0,
                    child: Column(
                      children: [
                        Icon(Icons.face, size: 64, color: Colors.white54),
                        SizedBox(height: 16),
                        Text(
                          "Position your face in the frame",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        SizedBox(height: 8),
                        Text(
                          "Make sure you have good lighting",
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 14,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
              ],
            );
          } else {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 20),
                  Text("Initializing camera..."),
                ],
              ),
            );
          }
        } else if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.error, size: 64, color: Colors.red),
                SizedBox(height: 20),
                Text("Camera Error"),
                SizedBox(height: 10),
                Text(
                  snapshot.error.toString(),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.red),
                ),
                SizedBox(height: 20),
                ElevatedButton(
                  onPressed: _initializeCameras,
                  child: Text("Retry"),
                ),
              ],
            ),
          );
        } else {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 20),
                Text("Setting up camera..."),
              ],
            ),
          );
        }
      },
    );
  }

  Widget _buildGlassesSelector() {
    return Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      child: Container(
        height: 180,
        decoration: BoxDecoration(
          color: Colors.black87,
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(20),
            topRight: Radius.circular(20),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black54,
              blurRadius: 10,
              spreadRadius: 2,
            ),
          ],
        ),
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                "Select Glasses Frame",
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),
            Expanded(
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: _glassesOptions.length,
                padding: EdgeInsets.symmetric(horizontal: 10),
                itemBuilder: (context, index) {
                  final glasses = _glassesOptions[index];
                  final isSelected = _selectedGlassesIndex == index;

                  return GestureDetector(
                    onTap: () => _selectGlasses(index),
                    child: Container(
                      width: 120,
                      margin: EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: isSelected ? Colors.blue.withOpacity(0.3) : Colors.grey.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(15),
                        border: Border.all(
                          color: isSelected ? Colors.blue : Colors.transparent,
                          width: 3,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black26,
                            blurRadius: 5,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (_imagesLoaded && _glassesImages.containsKey(glasses.imagePath))
                            Container(
                              height: 80,
                              padding: EdgeInsets.all(8),
                              child: Image.asset(
                                glasses.imagePath,
                                fit: BoxFit.contain,
                              ),
                            )
                          else
                            Container(
                              height: 80,
                              child: Center(
                                child: CircularProgressIndicator(),
                              ),
                            ),
                          SizedBox(height: 8),
                          Padding(
                            padding: EdgeInsets.symmetric(horizontal: 4),
                            child: Text(
                              glasses.name,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                              textAlign: TextAlign.center,
                              maxLines: 2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            SizedBox(height: 10),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _controller?.dispose();
    _faceDetector.close();
    for (var image in _glassesImages.values) {
      image.dispose();
    }
    super.dispose();
  }
}