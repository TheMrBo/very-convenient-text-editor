import 'dart:async';
import 'dart:convert';
import 'dart:io' as io;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../widgets/typing_verification_dialog.dart';

class EditorScreen extends StatefulWidget {
  const EditorScreen({super.key});

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  final TextEditingController _titleController =
  TextEditingController(text: 'Untitled document');
  final TextEditingController _contentController = TextEditingController();
  final FocusNode _editorFocusNode = FocusNode();

  String _committedText = "";
  bool _challengeActive = false;
  bool _isDebouncing = false;
  Timer? _debounceTimer;

  bool _isBold = false;
  bool _isItalic = false;
  bool _isUnderline = false;
  TextAlign _alignment = TextAlign.left;
  double _fontSize = 15.0;

  static const Duration _debounceDuration = Duration(milliseconds: 800);

  @override
  void initState() {
    super.initState();
    _contentController.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _contentController.removeListener(_onTextChanged);
    _titleController.dispose();
    _contentController.dispose();
    _editorFocusNode.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    if (_challengeActive) return;

    final currentText = _contentController.text;
    _debounceTimer?.cancel();

    if (currentText.length > _committedText.length) {
      setState(() => _isDebouncing = true);

      _debounceTimer = Timer(_debounceDuration, () {
        if (!mounted || _challengeActive) return;
        setState(() => _isDebouncing = false);

        final stagedText = _contentController.text;
        final insertedString = _extractInsertedText(_committedText, stagedText);

        if (insertedString.isEmpty) return;

        _challengeActive = true;
        _editorFocusNode.unfocus();

        WidgetsBinding.instance.addPostFrameCallback((_) {
          _triggerVerificationChallenge(insertedString, stagedText);
        });
      });
    } else {
      setState(() => _isDebouncing = false);
      _committedText = currentText;
    }
  }

  String _extractInsertedText(String oldText, String newText) {
    int prefixLen = 0;
    while (prefixLen < oldText.length &&
        prefixLen < newText.length &&
        oldText[prefixLen] == newText[prefixLen]) {
      prefixLen++;
    }

    int suffixLen = 0;
    while (suffixLen < (oldText.length - prefixLen) &&
        suffixLen < (newText.length - prefixLen) &&
        oldText[oldText.length - 1 - suffixLen] ==
            newText[newText.length - 1 - suffixLen]) {
      suffixLen++;
    }

    return newText.substring(prefixLen, newText.length - suffixLen);
  }

  Future<void> _triggerVerificationChallenge(
      String targetText, String stagedText) async {
    final result = await showDialog<VerificationResult>(
      context: context,
      barrierDismissible: false,
      builder: (context) =>
          TypingVerificationDialog(targetText: targetText),
    ) ??
        const VerificationResult(
          isCommitted: false,
          isMercyTriggered: false,
          rank: StyleRank.f,
          verifiedSubstring: '',
        );

    setState(() {
      _challengeActive = false;

      int prefixLen = 0;
      while (prefixLen < _committedText.length &&
          prefixLen < stagedText.length &&
          _committedText[prefixLen] == stagedText[prefixLen]) {
        prefixLen++;
      }

      int suffixLen = 0;
      while (suffixLen < (_committedText.length - prefixLen) &&
          suffixLen < (stagedText.length - prefixLen) &&
          _committedText[_committedText.length - 1 - suffixLen] ==
              stagedText[stagedText.length - 1 - suffixLen]) {
        suffixLen++;
      }

      final prefix = _committedText.substring(0, prefixLen);
      final suffix =
      _committedText.substring(_committedText.length - suffixLen);

      if (result.isCommitted && !result.isMercyTriggered) {
        // Complete verification match
        _committedText = stagedText;
        _contentController.text = _committedText;
        _contentController.selection = TextSelection.fromPosition(
          TextPosition(offset: prefixLen + targetText.length),
        );
      } else if (result.isMercyTriggered &&
          result.verifiedSubstring.isNotEmpty) {
        // Partial save: only keeps the verified substring
        _committedText = prefix + result.verifiedSubstring + suffix;
        _contentController.text = _committedText;
        _contentController.selection = TextSelection.fromPosition(
          TextPosition(offset: prefixLen + result.verifiedSubstring.length),
        );

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Rank ${result.rank.label} Mercy! Saved ${result.verifiedSubstring.length}/${targetText.length} characters.',
            ),
            backgroundColor: const Color(0xFFE65100),
            duration: const Duration(seconds: 2),
          ),
        );
      } else {
        // Total rollback on failure without mercy
        _contentController.text = _committedText;
        _contentController.selection = TextSelection.fromPosition(
          TextPosition(offset: prefixLen),
        );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Verification failed! Rank ${result.rank.label} (${(result.rank.mercyChance * 100).toInt()}% save missed). Input discarded.',
            ),
            backgroundColor: const Color(0xFFD32F2F),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    });

    _editorFocusNode.requestFocus();
  }

  String _getSanitizedFileName() {
    final rawTitle = _titleController.text.trim();
    if (rawTitle.isEmpty) return 'Untitled_document.txt';

    final clean = rawTitle.replaceAll(RegExp(r'[\\/:*?"<>| ]'), '_');
    return clean.endsWith('.txt') ? clean : '$clean.txt';
  }

  String _generateWatermarkedContent() {
    final now = DateTime.now();
    final timestamp =
        "${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}";
    final docTitle = _titleController.text.trim().isEmpty
        ? 'Untitled document'
        : _titleController.text.trim();

    return '''
================================================================================
                                GOOFY DOCS
                          Official Verified Document
================================================================================
Document Title : $docTitle
Exported At    : $timestamp
Character Count: ${_committedText.length}
Verification   : PASSED (Authenticated through Goofy Docs verification)
--------------------------------------------------------------------------------

$_committedText

--------------------------------------------------------------------------------
[WATERMARK: Authenticated & Verified in Goofy Docs - High-Precision Editor]
================================================================================
''';
  }

  Future<void> _saveToDevice() async {
    if (_committedText.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cannot save an empty document.'),
          backgroundColor: Color(0xFFE65100),
        ),
      );
      return;
    }

    try {
      final fileName = _getSanitizedFileName();
      final content = _generateWatermarkedContent();
      final bytes = Uint8List.fromList(utf8.encode(content));

      if (kIsWeb) {
        final xFile = XFile.fromData(
          bytes,
          name: fileName,
          mimeType: 'text/plain',
        );
        await xFile.saveTo(fileName);

        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Saved "$fileName" to browser downloads.'),
            backgroundColor: const Color(0xFF2E7D32),
          ),
        );
      } else {
        io.Directory? targetDirectory;
        if (io.Platform.isAndroid) {
          targetDirectory = io.Directory('/storage/emulated/0/Download');
          if (!await targetDirectory.exists()) {
            targetDirectory = await getExternalStorageDirectory();
          }
        } else {
          targetDirectory = await getApplicationDocumentsDirectory();
        }

        final file = io.File('${targetDirectory!.path}/$fileName');
        await file.writeAsString(content);

        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Saved to: ${file.path}'),
            backgroundColor: const Color(0xFF2E7D32),
            duration: const Duration(seconds: 4),
            action: SnackBarAction(
              label: 'Share',
              textColor: Colors.white,
              onPressed: () => Share.shareXFiles([XFile(file.path)]),
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to save: $e'),
          backgroundColor: const Color(0xFFD32F2F),
        ),
      );
    }
  }

  Future<void> _shareDocument() async {
    if (_committedText.trim().isEmpty) return;

    final watermarkedText = _generateWatermarkedContent();
    final bytes = Uint8List.fromList(utf8.encode(watermarkedText));
    final fileName = _getSanitizedFileName();

    await Share.shareXFiles(
      [XFile.fromData(bytes, name: fileName, mimeType: 'text/plain')],
      subject: _titleController.text.trim(),
      text: 'Verified document typed inside Goofy Docs',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: _buildGoofyDocsBanner(),
      body: Column(
        children: [
          _buildDocsToolbar(),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
              child: Center(
                child: Container(
                  constraints:
                  const BoxConstraints(maxWidth: 820, minHeight: 950),
                  padding:
                  const EdgeInsets.symmetric(horizontal: 56, vertical: 48),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: const Color(0xFFDCE2E9)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.06),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: TextField(
                    controller: _contentController,
                    focusNode: _editorFocusNode,
                    maxLines: null,
                    textAlign: _alignment,
                    style: TextStyle(
                      fontSize: _fontSize,
                      color: const Color(0xFF202124),
                      fontWeight: _isBold ? FontWeight.bold : FontWeight.normal,
                      fontStyle: _isItalic ? FontStyle.italic : FontStyle.normal,
                      decoration: _isUnderline
                          ? TextDecoration.underline
                          : TextDecoration.none,
                      height: 1.6,
                    ),
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      hintText:
                      'Type here... Pausing will prompt input verification.',
                      hintStyle: TextStyle(color: Color(0xFF9AA0A6)),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildGoofyDocsBanner() {
    return PreferredSize(
      preferredSize: const Size.fromHeight(76),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(
            bottom: BorderSide(color: Color(0xFFD0D7DE), width: 1.5),
          ),
          boxShadow: [
            BoxShadow(
              color: Color(0x0A000000),
              blurRadius: 4,
              offset: Offset(0, 2),
            ),
          ],
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: SafeArea(
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFE65100),
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x29E65100),
                      blurRadius: 6,
                      offset: Offset(0, 2),
                    )
                  ],
                ),
                child: const Icon(
                  Icons.edit_note_rounded,
                  color: Colors.white,
                  size: 24,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      children: [
                        const Text(
                          'Goofy Docs',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF202124),
                            letterSpacing: -0.2,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: SizedBox(
                            height: 28,
                            child: TextField(
                              controller: _titleController,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF3C4043),
                              ),
                              decoration: InputDecoration(
                                isDense: true,
                                filled: true,
                                fillColor: const Color(0xFFF1F3F4),
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 4),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(6),
                                  borderSide: BorderSide.none,
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(6),
                                  borderSide: const BorderSide(
                                      color: Color(0xFFE65100), width: 1.5),
                                ),
                                hintText: 'Untitled document',
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        _buildMenuLabel('File'),
                        _buildMenuLabel('Edit'),
                        _buildMenuLabel('View'),
                        _buildMenuLabel('Format'),
                        _buildMenuLabel('Tools'),
                        const SizedBox(width: 8),
                        if (_isDebouncing) ...[
                          const SizedBox(
                            width: 8,
                            height: 8,
                            child: CircularProgressIndicator(
                              strokeWidth: 1.5,
                              color: Color(0xFFE65100),
                            ),
                          ),
                          const SizedBox(width: 5),
                          const Text(
                            'Locking in 800ms...',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: Color(0xFFE65100),
                            ),
                          ),
                        ] else ...[
                          const Icon(
                            Icons.check_circle_outline,
                            size: 13,
                            color: Color(0xFF2E7D32),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${_committedText.length} verified chars',
                            style: const TextStyle(
                                fontSize: 11, color: Color(0xFF5F6368)),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.download_rounded,
                    color: Color(0xFF444746)),
                tooltip: 'Save to Device',
                onPressed: _saveToDevice,
              ),
              IconButton(
                icon: const Icon(Icons.share_outlined, color: Color(0xFF444746)),
                tooltip: 'Share Document',
                onPressed: _shareDocument,
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline,
                    color: Color(0xFF444746)),
                tooltip: 'Clear Document',
                onPressed: () {
                  _debounceTimer?.cancel();
                  setState(() {
                    _contentController.clear();
                    _committedText = "";
                    _isDebouncing = false;
                  });
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMenuLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w500,
          color: Color(0xFF5F6368),
        ),
      ),
    );
  }

  Widget _buildDocsToolbar() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: const Color(0xFFD0D7DE), width: 1.2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _buildToolbarToggle(
              icon: Icons.format_bold,
              isActive: _isBold,
              onPressed: () => setState(() => _isBold = !_isBold),
              tooltip: 'Bold',
            ),
            _buildToolbarToggle(
              icon: Icons.format_italic,
              isActive: _isItalic,
              onPressed: () => setState(() => _isItalic = !_isItalic),
              tooltip: 'Italic',
            ),
            _buildToolbarToggle(
              icon: Icons.format_underlined,
              isActive: _isUnderline,
              onPressed: () => setState(() => _isUnderline = !_isUnderline),
              tooltip: 'Underline',
            ),
            const VerticalDivider(
                width: 20, thickness: 1, color: Color(0xFFD0D7DE)),
            IconButton(
              icon:
              const Icon(Icons.remove, size: 18, color: Color(0xFF444746)),
              onPressed: () =>
                  setState(() => _fontSize = (_fontSize - 1).clamp(10, 36)),
              tooltip: 'Decrease Font Size',
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                '${_fontSize.toInt()}',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: Color(0xFF202124),
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.add, size: 18, color: Color(0xFF444746)),
              onPressed: () =>
                  setState(() => _fontSize = (_fontSize + 1).clamp(10, 36)),
              tooltip: 'Increase Font Size',
            ),
            const VerticalDivider(
                width: 20, thickness: 1, color: Color(0xFFD0D7DE)),
            _buildToolbarToggle(
              icon: Icons.format_align_left,
              isActive: _alignment == TextAlign.left,
              onPressed: () => setState(() => _alignment = TextAlign.left),
              tooltip: 'Align Left',
            ),
            _buildToolbarToggle(
              icon: Icons.format_align_center,
              isActive: _alignment == TextAlign.center,
              onPressed: () => setState(() => _alignment = TextAlign.center),
              tooltip: 'Align Center',
            ),
            _buildToolbarToggle(
              icon: Icons.format_align_right,
              isActive: _alignment == TextAlign.right,
              onPressed: () => setState(() => _alignment = TextAlign.right),
              tooltip: 'Align Right',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildToolbarToggle({
    required IconData icon,
    required bool isActive,
    required VoidCallback onPressed,
    required String tooltip,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 2),
      decoration: BoxDecoration(
        color: isActive ? const Color(0xFFFFF3E0) : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
      ),
      child: IconButton(
        icon: Icon(
          icon,
          size: 20,
          color: isActive ? const Color(0xFFE65100) : const Color(0xFF444746),
        ),
        onPressed: onPressed,
        tooltip: tooltip,
      ),
    );
  }
}