
import 'dart:io';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

void main() => runApp(const MakerApp());

class MakerApp extends StatelessWidget {
  const MakerApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Mohanad 3D Maker',
    theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFFF7A18), brightness: Brightness.dark), useMaterial3: true),
    home: const MakerHome(),
  );
}

class MakerHome extends StatefulWidget {
  const MakerHome({super.key});
  @override
  State<MakerHome> createState() => _MakerHomeState();
}

class _MakerHomeState extends State<MakerHome> {
  File? source;
  double depth = 0.22;
  int quality = 96;
  bool busy = false;
  String status = 'اختر صورة حتى تحوّلها إلى مجسّم ثلاثي الأبعاد';
  String? outputPath;

  Future<void> pick() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 100);
    if (x == null) return;
    setState(() { source = File(x.path); outputPath = null; status = 'الصورة جاهزة للتحويل'; });
  }

  Future<void> generate() async {
    if (source == null || busy) return;
    setState(() { busy = true; status = 'جاري بناء المجسّم وحفظ ملف GLB...'; });
    try {
      final bytes = await source!.readAsBytes();
      final decoded = img.decodeImage(bytes);
      if (decoded == null) throw Exception('تعذّر قراءة الصورة');
      final w = quality;
      final h = math.max(2, (w * decoded.height / decoded.width).round()).toInt();
      final resized = img.copyResize(decoded, width: w, height: h, interpolation: img.Interpolation.average);
      final png = Uint8List.fromList(img.encodePng(decoded));
      final glb = _buildGlb(resized, png, depth);
      final dir = await getApplicationDocumentsDirectory();
      final name = 'Mohanad_3D_${DateTime.now().millisecondsSinceEpoch}.glb';
      final out = File('${dir.path}/$name');
      await out.writeAsBytes(glb, flush: true);
      setState(() { outputPath = out.path; status = 'تم إنشاء النموذج بنجاح: $name'; });
    } catch (e) {
      setState(() => status = 'حدث خطأ: $e');
    } finally {
      setState(() => busy = false);
    }
  }

  Future<void> shareModel() async {
    if (outputPath == null) return;
    await Share.shareXFiles([XFile(outputPath!)], text: 'نموذج ثلاثي الأبعاد من Mohanad 3D Maker');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('MOHANAD 3D MAKER'), centerTitle: true),
      body: ListView(padding: const EdgeInsets.all(18), children: [
        Container(height: 230, decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.white24)),
          child: source == null ? const Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.view_in_ar, size: 70, color: Color(0xFFFF7A18)), SizedBox(height: 12), Text('معاينة الصورة قبل التحويل')]))
          : ClipRRect(borderRadius: BorderRadius.circular(20), child: Image.file(source!, fit: BoxFit.contain))),
        const SizedBox(height: 18),
        FilledButton.icon(onPressed: busy ? null : pick, icon: const Icon(Icons.photo_library), label: const Text('اختيار صورة من الهاتف')),
        const SizedBox(height: 20),
        Text('عمق المجسّم: ${depth.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.bold)),
        Slider(value: depth, min: 0.03, max: 0.8, divisions: 77, label: depth.toStringAsFixed(2), onChanged: (v) => setState(() => depth = v)),
        const SizedBox(height: 8),
        const Text('جودة الشبكة', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        SegmentedButton<int>(segments: const [ButtonSegment(value: 48, label: Text('منخفضة')), ButtonSegment(value: 96, label: Text('متوسطة')), ButtonSegment(value: 160, label: Text('عالية'))], selected: {quality}, onSelectionChanged: (s) => setState(() => quality = s.first)),
        const SizedBox(height: 18),
        FilledButton.icon(onPressed: (source == null || busy) ? null : generate, icon: busy ? const SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2)) : const Icon(Icons.auto_awesome), label: Text(busy ? 'جاري الإنشاء...' : 'إنشاء نموذج 3D وتصدير GLB')),
        const SizedBox(height: 12),
        if (outputPath != null) OutlinedButton.icon(onPressed: shareModel, icon: const Icon(Icons.share), label: const Text('مشاركة / حفظ ملف GLB')),
        Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(14)), child: Text(status)),
        const SizedBox(height: 18),
        const Text('مهم: هذا الإصدار ينشئ سطحاً ثلاثي الأبعاد بارزاً من درجات سطوع الصورة، ويضع الصورة الأصلية كخامة على المجسّم. لا يستنتج الأجزاء المخفية أو ظهر الجسم. يعمل محلياً ولا يحتاج إنترنت بعد تثبيت التطبيق.', style: TextStyle(color: Colors.white70, height: 1.5)),
      ]),
    );
  }
}

Uint8List _buildGlb(img.Image im, Uint8List png, double depth) {
  final int w = im.width, h = im.height;
  final positions = <double>[], normals = <double>[], uvs = <double>[];
  final indices = <int>[];
  double heightAt(int x, int y) {
    final p = im.getPixel(x, y);
    final lum = (0.2126 * p.r + 0.7152 * p.g + 0.0722 * p.b) / 255.0;
    return (lum - 0.5) * depth;
  }
  for (int y=0; y<h; y++) {
    for (int x=0; x<w; x++) {
      final xx = (x/(w-1)-0.5).toDouble();
      final yy = (0.5-y/(h-1)).toDouble();
      final z = heightAt(x,y);
      positions.addAll([xx, yy, z]);
      final xl = math.max(0,x-1), xr = math.min(w-1,x+1);
      final yu = math.max(0,y-1), yd = math.min(h-1,y+1);
      final dx = heightAt(xr,y)-heightAt(xl,y);
      final dy = heightAt(x,yd)-heightAt(x,yu);
      var nx = -dx*2, ny = dy*2, nz = 1.0;
      final len = math.sqrt(nx*nx+ny*ny+nz*nz);
      normals.addAll([nx/len,ny/len,nz/len]);
      uvs.addAll([x/(w-1), 1-y/(h-1)]);
    }
  }
  for (int y=0; y<h-1; y++) {
    for (int x=0; x<w-1; x++) {
      final a=y*w+x, b=a+1, c=a+w, d=c+1;
      indices.addAll([a,c,b,b,c,d]);
    }
  }
  final bin = BytesBuilder();
  int align4() { while (bin.length % 4 != 0) { bin.addByte(0); } return bin.length; }
  final posOffset=align4(); for(final v in positions) _f32(bin,v);
  final normOffset=align4(); for(final v in normals) _f32(bin,v);
  final uvOffset=align4(); for(final v in uvs) _f32(bin,v);
  final idxOffset=align4(); for(final v in indices) _u32(bin,v);
  final pngOffset=align4(); bin.add(png);
  final binary=bin.toBytes();

  final minZ=positions.where((e)=>false).isEmpty ? -depth/2 : -depth/2;
  final maxZ=depth/2;
  final jsonMap = {
    "asset":{"version":"2.0","generator":"Mohanad 3D Maker Offline"},
    "scene":0,"scenes":[{"nodes":[0]}],"nodes":[{"mesh":0}],
    "meshes":[{"primitives":[{"attributes":{"POSITION":0,"NORMAL":1,"TEXCOORD_0":2},"indices":3,"material":0}]}],
    "materials":[{"pbrMetallicRoughness":{"baseColorTexture":{"index":0},"metallicFactor":0.0,"roughnessFactor":0.85},"doubleSided":true}],
    "textures":[{"source":0,"sampler":0}],
    "samplers":[{"magFilter":9729,"minFilter":9987,"wrapS":10497,"wrapT":10497}],
    "images":[{"bufferView":4,"mimeType":"image/png"}],
    "accessors":[
      {"bufferView":0,"componentType":5126,"count":w*h,"type":"VEC3","min":[-0.5,-0.5,minZ],"max":[0.5,0.5,maxZ]},
      {"bufferView":1,"componentType":5126,"count":w*h,"type":"VEC3"},
      {"bufferView":2,"componentType":5126,"count":w*h,"type":"VEC2"},
      {"bufferView":3,"componentType":5125,"count":indices.length,"type":"SCALAR"}
    ],
    "bufferViews":[
      {"buffer":0,"byteOffset":posOffset,"byteLength":w*h*12,"target":34962},
      {"buffer":0,"byteOffset":normOffset,"byteLength":w*h*12,"target":34962},
      {"buffer":0,"byteOffset":uvOffset,"byteLength":w*h*8,"target":34962},
      {"buffer":0,"byteOffset":idxOffset,"byteLength":indices.length*4,"target":34963},
      {"buffer":0,"byteOffset":pngOffset,"byteLength":png.length}
    ],
    "buffers":[{"byteLength":binary.length}]
  };
  final j=Uint8List.fromList(__importEncode(jsonMap));
  final jsonPadded=_pad4(j,32), binPadded=_pad4(binary,0);
  final total=12+8+jsonPadded.length+8+binPadded.length;
  final out=BytesBuilder();
  _u32(out,0x46546C67); _u32(out,2); _u32(out,total);
  _u32(out,jsonPadded.length); _u32(out,0x4E4F534A); out.add(jsonPadded);
  _u32(out,binPadded.length); _u32(out,0x004E4942); out.add(binPadded);
  return out.toBytes();
}

List<int> __importEncode(Map<String,dynamic> m) => utf8Bytes(jsonEncode(m));
Uint8List utf8Bytes(String s) => Uint8List.fromList(s.codeUnits);
Uint8List _pad4(Uint8List b, int padByte) { final n=(4-b.length%4)%4; return Uint8List.fromList([...b,...List.filled(n,padByte)]); }
void _f32(BytesBuilder b,double v) { final d=ByteData(4)..setFloat32(0,v,Endian.little); b.add(d.buffer.asUint8List()); }
void _u32(BytesBuilder b,int v) { final d=ByteData(4)..setUint32(0,v,Endian.little); b.add(d.buffer.asUint8List()); }