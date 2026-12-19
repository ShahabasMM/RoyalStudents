import 'dart:typed_data';

import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/student_data_service.dart';

class QuestionBankScreen extends StatefulWidget {
  const QuestionBankScreen({super.key});

  @override
  State<QuestionBankScreen> createState() => _QuestionBankScreenState();
}

class _QuestionBankScreenState extends State<QuestionBankScreen> {
  static const brown = Color(0xFF4B4038);
  static const border = Color(0xFFD6CBC0);
  static const background = Color(0xFFF7F2EB);
  final client = Supabase.instance.client;
  List<Map<String, dynamic>> papers = [];
  Map<String, String> previews = {};
  String selectedYear = '';
  String error = '';
  bool loading = true;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      error = '';
    });
    try {
      final student = await StudentDataService.currentStudent();
      if (student.course.isEmpty || student.batch.isEmpty) {
        throw Exception('Your course or batch is missing. Contact the office.');
      }
      final course = await client
          .from('syllabus_courses')
          .select('id')
          .ilike('name', student.course.trim())
          .maybeSingle();
      final List<Map<String, dynamic>> rows = course == null
          ? []
          : List<Map<String, dynamic>>.from(await client
              .from('question_bank_papers')
              .select('id,name,paper_year,pdf_path,preview_path,batch,semester')
              .eq('course_id', course['id'])
              .eq('batch', student.batch)
              .eq('semester', student.semester)
              .order('paper_year', ascending: false)
              .order('created_at', ascending: false));
      final urls = <String, String>{};
      await Future.wait(rows.map((paper) async {
        try {
          final path = '${paper['preview_path']}';
          urls[path] = await client.storage
              .from('question-bank')
              .createSignedUrl(path, 3600);
        } catch (_) {
          /* The PDF remains available if its thumbnail cannot load. */
        }
      }));
      if (!mounted) return;
      final years = rows.map((p) => '${p['paper_year']}').toSet();
      setState(() {
        papers = rows;
        previews = urls;
        if (!years.contains(selectedYear)) {
          selectedYear = rows.isEmpty ? '' : '${rows.first['paper_year']}';
        }
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<Uint8List> _bytes(Map<String, dynamic> paper) =>
      client.storage.from('question-bank').download('${paper['pdf_path']}');

  Future<void> _open(Map<String, dynamic> paper,
      {required bool download}) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final bytes = await _bytes(paper);
      if (!mounted) return;
      if (download) {
        final name =
            '${paper['name']}'.replaceAll(RegExp(r'[/\\:*?"<>|]'), '_');
        await FileSaver.instance.saveFile(
            name: name,
            bytes: bytes,
            fileExtension: 'pdf',
            mimeType: MimeType.pdf);
      } else {
        await Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => Scaffold(
                  backgroundColor: background,
                  appBar: AppBar(
                      title: Text('${paper['name']}',
                          overflow: TextOverflow.ellipsis)),
                  body: PdfViewer.data(
                    bytes,
                    sourceName: '${paper['name']}.pdf',
                    params: const PdfViewerParams(
                      backgroundColor: background,
                      layoutStrategy: SequentialPagesLayout(
                        margin: 0,
                        spacing: 12,
                        fitMode: PdfFitMode.fill,
                      ),
                      pageDropShadow:
                          BoxShadow(color: Color(0x334B4038), blurRadius: 8),
                    ),
                  ),
                )));
      }
    } catch (e) {
      if (mounted) {
        setState(() => error =
            'Could not ${download ? 'download' : 'open'} the paper. Please try again.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final years = papers.map((p) => '${p['paper_year']}').toSet().toList();
    final visible =
        papers.where((p) => '${p['paper_year']}' == selectedYear).toList();
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(title: const Text('Question Bank')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(12, 18, 12, 24),
          children: [
            const Text('Model Papers',
                style: TextStyle(
                    color: brown, fontSize: 27, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            const Text('Papers for your course, batch and semester',
                style: TextStyle(color: Color(0xFF74685E))),
            const SizedBox(height: 20),
            if (loading || busy) const LinearProgressIndicator(color: brown),
            if (error.isNotEmpty) ...[
              Text(error, style: const TextStyle(color: Colors.red)),
              TextButton(onPressed: _load, child: const Text('Retry')),
            ],
            if (!loading && error.isEmpty && papers.isEmpty)
              const Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Center(
                      child: Text(
                          'No model papers available for your class yet.'))),
            if (years.isNotEmpty) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFE9E1D5),
                  border: Border.all(color: border),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: const [
                    BoxShadow(
                        color: Color(0x144B4038),
                        blurRadius: 8,
                        offset: Offset(0, 3)),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(children: [
                        for (final year in years)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: Semantics(
                              selected: selectedYear == year,
                              child: TextButton(
                                style: TextButton.styleFrom(
                                  backgroundColor: selectedYear == year
                                      ? brown
                                      : const Color(0xFFF8F4EE),
                                  foregroundColor: selectedYear == year
                                      ? Colors.white
                                      : brown,
                                  minimumSize: const Size(68, 38),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    side: BorderSide(
                                        color: selectedYear == year
                                            ? brown
                                            : border),
                                  ),
                                  textStyle: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700),
                                ),
                                onPressed: () =>
                                    setState(() => selectedYear = year),
                                child: Text(year),
                              ),
                            ),
                          ),
                      ]),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              for (final paper in visible) _paperCard(paper),
            ],
          ],
        ),
      ),
    );
  }

  Widget _paperCard(Map<String, dynamic> paper) {
    final url = previews['${paper['preview_path']}'];
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 18),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: border),
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
              color: Color(0x124B4038), blurRadius: 18, offset: Offset(0, 6))
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        InkWell(
          onTap: busy ? null : () => _open(paper, download: false),
          child: SizedBox(
            height: 230,
            width: double.infinity,
            child: Stack(fit: StackFit.expand, children: [
              const ColoredBox(color: Color(0xFFECE4DB)),
              if (url != null)
                Image.network(url,
                    fit: BoxFit.fitWidth,
                    alignment: Alignment.topCenter,
                    errorBuilder: (_, __, ___) => const Center(
                        child: Icon(Icons.picture_as_pdf_rounded,
                            size: 48, color: brown))),
              if (url == null)
                const Center(
                    child: Icon(Icons.picture_as_pdf_rounded,
                        size: 48, color: brown)),
              Positioned(
                  left: 12,
                  bottom: 12,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                        color: brown, borderRadius: BorderRadius.circular(20)),
                    child: const Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.picture_as_pdf_rounded,
                          color: Colors.white, size: 15),
                      SizedBox(width: 5),
                      Text('PDF preview',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w700)),
                    ]),
                  )),
            ]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('${paper['name']}',
                style: const TextStyle(
                    fontSize: 20, fontWeight: FontWeight.w800, color: brown)),
            const SizedBox(height: 5),
            Text('${paper['paper_year']}  •  Semester ${paper['semester']}',
                style: const TextStyle(
                    color: Color(0xFF74685E),
                    fontWeight: FontWeight.w600,
                    fontSize: 13)),
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                  backgroundColor: brown,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12))),
              onPressed: busy ? null : () => _open(paper, download: false),
              icon: const Icon(Icons.visibility_rounded, size: 19),
              label: const Text('Preview PDF'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                  foregroundColor: brown,
                  side: const BorderSide(color: border),
                  minimumSize: const Size.fromHeight(46),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12))),
              onPressed: busy ? null : () => _open(paper, download: true),
              icon: const Icon(Icons.download_rounded, size: 19),
              label: const Text('Download PDF'),
            ),
          ]),
        ),
      ]),
    );
  }
}
