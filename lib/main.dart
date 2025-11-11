import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  runApp(const CardReplacementApp());
}

class CardReplacementApp extends StatelessWidget {
  const CardReplacementApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Debit Card Replacement',
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF0B57D0),
        inputDecorationTheme: const InputDecorationTheme(
          border: OutlineInputBorder(),
          isDense: true,
        ),
      ),
      home: const CardReplacementFormPage(),
    );
  }
}

enum SearchMode { nid, passport }

typedef Json = Map<String, dynamic>;

class CardReplacementFormPage extends StatefulWidget {
  const CardReplacementFormPage({super.key});

  @override
  State<CardReplacementFormPage> createState() =>
      _CardReplacementFormPageState();
}

class _CardReplacementFormPageState extends State<CardReplacementFormPage> {
  final _formKey = GlobalKey<FormState>();

  // --- Search state ---
  SearchMode _mode = SearchMode.nid;
  final _nidCtrl = TextEditingController();
  final _passportCtrl = TextEditingController();
  bool _lookedUp = false;

  // --- Auto-read (after lookup) ---
  final _applicationCtrl = TextEditingController();
  final _customerIdCtrl = TextEditingController();
  String _lockedIdentifier = '';

  // --- Editable fields ---
  final _branchUserCtrl = TextEditingController();
  DateTime _creationDate = DateTime.now();
  final _branchNameCtrl = TextEditingController();
  final _branchNumberCtrl = TextEditingController();
  final _titleCtrl = TextEditingController();
  final _firstNameCtrl = TextEditingController();
  final _lastNameCtrl = TextEditingController();
  final _englishNameCtrl = TextEditingController();
  final _arabicNameCtrl = TextEditingController();
  final _homePhoneCtrl = TextEditingController();
  final _mobileCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _nationalityCtrl = TextEditingController(text: 'EG');
  String? _gender; // 'M' | 'F'
  DateTime? _birthDate;

  // --- Defaults & preferences ---
  String _applicationSource = 'Call Center';
  String _preferredLanguage = 'AR'; // AR | EN
  DateTime _registrationDate = DateTime.now();

  // --- Attachment ---
  Uint8List? _cardImageBytes;
  String? _cardImageName;

  // --- Misc ---
  final _commentsCtrl = TextEditingController();
  bool _agree = false;

  // --- Loading states ---
  bool _lookupLoading = false;
  bool _submitLoading = false;

  static const _draftKey = 'card_replacement_draft_v1';

  @override
  void initState() {
    super.initState();
    _loadDraft();
  }

  @override
  void dispose() {
    _nidCtrl.dispose();
    _passportCtrl.dispose();
    _applicationCtrl.dispose();
    _customerIdCtrl.dispose();
    _branchUserCtrl.dispose();
    _branchNameCtrl.dispose();
    _branchNumberCtrl.dispose();
    _titleCtrl.dispose();
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _englishNameCtrl.dispose();
    _arabicNameCtrl.dispose();
    _homePhoneCtrl.dispose();
    _mobileCtrl.dispose();
    _emailCtrl.dispose();
    _nationalityCtrl.dispose();
    _commentsCtrl.dispose();
    super.dispose();
  }

  // ----------------- Helpers -----------------
  String _fmtDate(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

  bool get _requiredIdentifierValid => _mode == SearchMode.nid
      ? RegExp(r'^\d{14}\$').hasMatch(_nidCtrl.text)
      : RegExp(r'^[a-zA-Z0-9]{6,20}\$').hasMatch(_passportCtrl.text);

  bool _validEmail(String v) =>
      v.isEmpty || RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+\$').hasMatch(v);
  bool _validPhone(String v) =>
      v.isEmpty || RegExp(r'^[0-9+\-()\s]{6,20}\$').hasMatch(v);

  bool get _hasAttachment => _cardImageBytes != null;

  bool get _canSubmit {
    return _lookedUp &&
        _requiredIdentifierValid &&
        _hasAttachment &&
        _validEmail(_emailCtrl.text) &&
        _validPhone(_homePhoneCtrl.text) &&
        _validPhone(_mobileCtrl.text) &&
        _agree;
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final x = await picker.pickImage(source: ImageSource.gallery);
    if (x == null) return;

    final name = x.name.toLowerCase();
    final okExt =
        name.endsWith('.png') ||
        name.endsWith('.jpg') ||
        name.endsWith('.jpeg');
    if (!okExt) {
      if (mounted) _toast('Only PNG / JPG / JPEG allowed');
      return;
    }

    final bytes = await x.readAsBytes();
    final sizeMb = bytes.lengthInBytes / (1024 * 1024);
    if (sizeMb > 5) {
      if (mounted) _toast('File too large (max 5MB)');
      return;
    }

    setState(() {
      _cardImageBytes = bytes;
      _cardImageName = x.name;
    });
  }

  Future<void> _lookupCustomer() async {
    if (!_requiredIdentifierValid) {
      _toast(
        _mode == SearchMode.nid
            ? 'National ID must be exactly 14 digits'
            : 'Passport must be alphanumeric (6–20)',
      );
      return;
    }
    setState(() => _lookupLoading = true);
    await Future.delayed(const Duration(milliseconds: 900));

    final rnd = (100000 + (DateTime.now().microsecondsSinceEpoch % 900000))
        .toString();
    setState(() {
      _lookedUp = true;
      _applicationCtrl.text = 'APP-$rnd';
      _customerIdCtrl.text = 'CUST-$rnd';
      _lockedIdentifier = _mode == SearchMode.nid
          ? _nidCtrl.text
          : _passportCtrl.text;

      // Example prefill from integration
      _firstNameCtrl.text = _firstNameCtrl.text.isEmpty
          ? 'Ahmed'
          : _firstNameCtrl.text;
      _lastNameCtrl.text = _lastNameCtrl.text.isEmpty
          ? 'Mahmoud'
          : _lastNameCtrl.text;
      _mobileCtrl.text = _mobileCtrl.text.isEmpty
          ? '+201012345678'
          : _mobileCtrl.text;
      _emailCtrl.text = _emailCtrl.text.isEmpty
          ? 'ahmed.mahmoud@example.com'
          : _emailCtrl.text;
    });
    setState(() => _lookupLoading = false);
  }

  Future<void> _saveDraft() async {
    final prefs = await SharedPreferences.getInstance();
    final data = <String, dynamic>{
      'mode': _mode.name,
      'nid': _nidCtrl.text,
      'passport': _passportCtrl.text,
      'lookedUp': _lookedUp,
      'application': _applicationCtrl.text,
      'customerId': _customerIdCtrl.text,
      'lockedIdentifier': _lockedIdentifier,
      'branchUser': _branchUserCtrl.text,
      'creationDate': _creationDate.toIso8601String(),
      'branchName': _branchNameCtrl.text,
      'branchNumber': _branchNumberCtrl.text,
      'title': _titleCtrl.text,
      'firstName': _firstNameCtrl.text,
      'lastName': _lastNameCtrl.text,
      'englishName': _englishNameCtrl.text,
      'arabicName': _arabicNameCtrl.text,
      'homePhone': _homePhoneCtrl.text,
      'mobile': _mobileCtrl.text,
      'email': _emailCtrl.text,
      'nationality': _nationalityCtrl.text,
      'gender': _gender,
      'birthDate': _birthDate?.toIso8601String(),
      'applicationSource': _applicationSource,
      'preferredLanguage': _preferredLanguage,
      'registrationDate': _registrationDate.toIso8601String(),
      'comments': _commentsCtrl.text,
      'agree': _agree,
      // image bytes intentionally not persisted
    };
    await prefs.setString(_draftKey, jsonEncode(data));
    _toast('Draft saved locally');
  }

  Future<void> _loadDraft() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_draftKey);
    if (raw == null) return;
    try {
      final Json d = jsonDecode(raw);
      setState(() {
        _mode = (d['mode'] == 'passport')
            ? SearchMode.passport
            : SearchMode.nid;
        _nidCtrl.text = d['nid'] ?? '';
        _passportCtrl.text = d['passport'] ?? '';
        _lookedUp = d['lookedUp'] ?? false;
        _applicationCtrl.text = d['application'] ?? '';
        _customerIdCtrl.text = d['customerId'] ?? '';
        _lockedIdentifier = d['lockedIdentifier'] ?? '';
        _branchUserCtrl.text = d['branchUser'] ?? '';
        _creationDate =
            DateTime.tryParse(d['creationDate'] ?? '') ?? DateTime.now();
        _branchNameCtrl.text = d['branchName'] ?? '';
        _branchNumberCtrl.text = d['branchNumber'] ?? '';
        _titleCtrl.text = d['title'] ?? '';
        _firstNameCtrl.text = d['firstName'] ?? '';
        _lastNameCtrl.text = d['lastName'] ?? '';
        _englishNameCtrl.text = d['englishName'] ?? '';
        _arabicNameCtrl.text = d['arabicName'] ?? '';
        _homePhoneCtrl.text = d['homePhone'] ?? '';
        _mobileCtrl.text = d['mobile'] ?? '';
        _emailCtrl.text = d['email'] ?? '';
        _nationalityCtrl.text = d['nationality'] ?? 'EG';
        _gender = d['gender'];
        _birthDate = d['birthDate'] != null
            ? DateTime.tryParse(d['birthDate'])
            : null;
        _applicationSource = d['applicationSource'] ?? 'Call Center';
        _preferredLanguage = d['preferredLanguage'] ?? 'AR';
        _registrationDate =
            DateTime.tryParse(d['registrationDate'] ?? '') ?? DateTime.now();
        _commentsCtrl.text = d['comments'] ?? '';
        _agree = d['agree'] ?? false;
      });
    } catch (_) {
      // ignore parse errors
    }
  }

  Future<void> _clearDraft() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_draftKey);
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _pickDate({required bool isCreation}) async {
    final initial = isCreation
        ? _creationDate
        : (_birthDate ?? DateTime(1990, 1, 1));
    final first = DateTime(1900);
    final last = DateTime(2100);
    final res = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
    );
    if (res != null) {
      setState(() {
        if (isCreation) {
          _creationDate = res;
        } else {
          _birthDate = res;
        }
      });
    }
  }

  Future<void> _pickRegistrationDate() async {
    final res = await showDatePicker(
      context: context,
      initialDate: _registrationDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (res != null) setState(() => _registrationDate = res);
  }

  Future<void> _submit() async {
    if (!_canSubmit) {
      _toast('Please complete required fields');
      return;
    }
    if (!_formKey.currentState!.validate()) return;

    setState(() => _submitLoading = true);
    await Future.delayed(const Duration(milliseconds: 1200));
    setState(() => _submitLoading = false);

    await _clearDraft();
    if (mounted) {
      _toast(
        'Request submitted and routed to the next workflow stage (simulated).',
      );
      setState(() {
        _lookedUp = false;
        _applicationCtrl.clear();
        _customerIdCtrl.clear();
        _lockedIdentifier = '';
        _nidCtrl.clear();
        _passportCtrl.clear();
        _branchUserCtrl.clear();
        _branchNameCtrl.clear();
        _branchNumberCtrl.clear();
        _titleCtrl.clear();
        _firstNameCtrl.clear();
        _lastNameCtrl.clear();
        _englishNameCtrl.clear();
        _arabicNameCtrl.clear();
        _homePhoneCtrl.clear();
        _mobileCtrl.clear();
        _emailCtrl.clear();
        _nationalityCtrl.text = 'EG';
        _gender = null;
        _birthDate = null;
        _applicationSource = 'Call Center';
        _preferredLanguage = 'AR';
        _registrationDate = DateTime.now();
        _commentsCtrl.clear();
        _agree = false;
        _cardImageBytes = null;
        _cardImageName = null;
      });
    }
  }

  void _cancel() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel request?'),
        content: const Text('Unsaved changes will be lost.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('No'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Yes, cancel'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await _clearDraft();
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const CardReplacementFormPage()),
      );
    }
  }

  // ----------------- UI -----------------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Debit Card Replacement'),
        actions: const [SizedBox(width: 8)],
      ),
      body: Form(
        key: _formKey,
        child: Scrollbar(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _headerNote(),
                const SizedBox(height: 12),
                _customerLookupCard(),
                const SizedBox(height: 12),
                _detailsCard(),
                const SizedBox(height: 12),
                _attachmentCard(),
                const SizedBox(height: 80),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: _footerBar(),
    );
  }

  Widget _headerNote() {
    return Row(
      children: [
        const Icon(Icons.info_outline, size: 18),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            'Activity ID: CC01  •  Alias: Initiation Card Replacement Request  •  Mandatory: attach card image before submitting',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }

  Widget _sectionCard({required String title, required Widget child}) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }

  Widget _customerLookupCard() {
    return _sectionCard(
      title: 'Customer Lookup',
      child: Column(
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ChoiceChip(
                label: const Text('National ID'),
                selected: _mode == SearchMode.nid,
                onSelected: (_) {
                  if (_lookedUp) return; // prevent switching after lookup
                  setState(() => _mode = SearchMode.nid);
                },
              ),
              ChoiceChip(
                label: const Text('Passport'),
                selected: _mode == SearchMode.passport,
                onSelected: (_) {
                  if (_lookedUp) return;
                  setState(() => _mode = SearchMode.passport);
                },
              ),
              const SizedBox(width: 16),
              FilledButton.icon(
                onPressed: _lookupLoading ? null : _lookupCustomer,
                icon: _lookupLoading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.search),
                label: const Text('Lookup'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _mode == SearchMode.nid
                      ? _nidCtrl
                      : _passportCtrl,
                  enabled: !_lookedUp,
                  maxLength: _mode == SearchMode.nid ? 14 : 20,
                  decoration: InputDecoration(
                    labelText: _mode == SearchMode.nid
                        ? 'National ID *'
                        : 'Passport Number *',
                    hintText: _mode == SearchMode.nid
                        ? '14 digits'
                        : 'Alphanumeric (6–20)',
                    counterText: '',
                  ),
                  validator: (_) {
                    if (!_requiredIdentifierValid) {
                      return _mode == SearchMode.nid
                          ? 'National ID must be exactly 14 digits'
                          : 'Passport must be alphanumeric (6–20)';
                    }
                    return null;
                  },
                  onChanged: (_) => setState(() {}),
                  keyboardType: TextInputType.number,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _applicationCtrl,
                  enabled: false,
                  decoration: const InputDecoration(
                    labelText: 'Application # (auto)',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _customerIdCtrl,
                  enabled: false,
                  decoration: const InputDecoration(
                    labelText: 'Customer ID (auto)',
                  ),
                ),
              ),
            ],
          ),
          if (_lookedUp) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.check_circle, color: Colors.teal, size: 18),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Customer found. Identifier locked: $_lockedIdentifier',
                    style: const TextStyle(color: Colors.teal),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _detailsCard() {
    return _sectionCard(
      title: 'Customer & Request Details',
      child: Column(
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _w(
                300,
                TextFormField(
                  controller: _branchUserCtrl,
                  decoration: const InputDecoration(labelText: 'Branch User'),
                ),
              ),
              _w(
                220,
                _dateField(
                  'Creation Date',
                  _fmtDate(_creationDate),
                  () => _pickDate(isCreation: true),
                ),
              ),
              _w(
                320,
                TextFormField(
                  controller: _branchNameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'User Branch (Name)',
                  ),
                ),
              ),
              _w(
                180,
                TextFormField(
                  controller: _branchNumberCtrl,
                  decoration: const InputDecoration(
                    labelText: 'User Branch (Number)',
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 24),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _w(
                160,
                TextFormField(
                  controller: _titleCtrl,
                  decoration: const InputDecoration(labelText: 'Title'),
                ),
              ),
              _w(
                220,
                TextFormField(
                  controller: _firstNameCtrl,
                  decoration: const InputDecoration(labelText: 'First Name'),
                ),
              ),
              _w(
                220,
                TextFormField(
                  controller: _lastNameCtrl,
                  decoration: const InputDecoration(labelText: 'Last Name'),
                ),
              ),
              _w(
                180,
                DropdownButtonFormField<String>(
                  value: _gender,
                  items: const [
                    DropdownMenuItem(value: 'M', child: Text('Male')),
                    DropdownMenuItem(value: 'F', child: Text('Female')),
                  ],
                  onChanged: (v) => setState(() => _gender = v),
                  decoration: const InputDecoration(labelText: 'Gender'),
                ),
              ),
              _w(
                200,
                _dateField(
                  'Birth Date',
                  _birthDate != null ? _fmtDate(_birthDate!) : '',
                  () => _pickDate(isCreation: false),
                ),
              ),
              _w(
                360,
                TextFormField(
                  controller: _englishNameCtrl,
                  decoration: const InputDecoration(labelText: 'English Name'),
                ),
              ),
              _w(
                360,
                TextFormField(
                  textAlign: TextAlign.right,
                  controller: _arabicNameCtrl,
                  decoration: const InputDecoration(labelText: 'Arabic Name'),
                ),
              ),
              _w(
                220,
                TextFormField(
                  controller: _homePhoneCtrl,
                  decoration: const InputDecoration(labelText: 'Home Phone'),
                  validator: (v) =>
                      _validPhone(v ?? '') ? null : 'Invalid phone',
                ),
              ),
              _w(
                220,
                TextFormField(
                  controller: _mobileCtrl,
                  decoration: const InputDecoration(labelText: 'Mobile'),
                  validator: (v) =>
                      _validPhone(v ?? '') ? null : 'Invalid phone',
                ),
              ),
              _w(
                280,
                TextFormField(
                  controller: _emailCtrl,
                  decoration: const InputDecoration(labelText: 'Email'),
                  validator: (v) =>
                      _validEmail(v ?? '') ? null : 'Invalid email',
                ),
              ),
              _w(
                160,
                TextFormField(
                  controller: _nationalityCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nationality (e.g., EG)',
                  ),
                ),
              ),
              _w(
                240,
                DropdownButtonFormField<String>(
                  value: _applicationSource,
                  items: const [
                    DropdownMenuItem(
                      value: 'Internet Banking',
                      child: Text('Internet Banking'),
                    ),
                    DropdownMenuItem(
                      value: 'Mobile Banking',
                      child: Text('Mobile Banking'),
                    ),
                    DropdownMenuItem(value: 'IVR', child: Text('IVR')),
                    DropdownMenuItem(value: 'Branch', child: Text('Branch')),
                    DropdownMenuItem(
                      value: 'Call Center',
                      child: Text('Call Center'),
                    ),
                    DropdownMenuItem(
                      value: 'Call Center Sales',
                      child: Text('Call Center Sales'),
                    ),
                  ],
                  onChanged: (v) =>
                      setState(() => _applicationSource = v ?? 'Call Center'),
                  decoration: const InputDecoration(
                    labelText: 'Application Source',
                  ),
                ),
              ),
              _w(
                240,
                DropdownButtonFormField<String>(
                  value: _preferredLanguage,
                  items: const [
                    DropdownMenuItem(value: 'AR', child: Text('Arabic')),
                    DropdownMenuItem(value: 'EN', child: Text('English')),
                  ],
                  onChanged: (v) =>
                      setState(() => _preferredLanguage = v ?? 'AR'),
                  decoration: const InputDecoration(
                    labelText: 'Preferred Language',
                  ),
                ),
              ),
              _w(
                220,
                _dateField(
                  'Registration Date',
                  _fmtDate(_registrationDate),
                  _pickRegistrationDate,
                ),
              ),
              _w(
                360,
                TextFormField(
                  controller: _commentsCtrl,
                  decoration: const InputDecoration(labelText: 'Comments'),
                  maxLines: 4,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _attachmentCard() {
    return _sectionCard(
      title: 'Attachment *',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: _pickImage,
                icon: const Icon(Icons.upload),
                label: const Text('Choose Card Image (front)'),
              ),
              if (_cardImageName != null)
                Text(
                  _cardImageName!,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          ),
          const SizedBox(height: 12),
          AspectRatio(
            aspectRatio: 16 / 6,
            child: Container(
              decoration: BoxDecoration(
                border: Border.all(color: Theme.of(context).dividerColor),
                borderRadius: BorderRadius.circular(12),
              ),
              clipBehavior: Clip.antiAlias,
              child: _cardImageBytes == null
                  ? Center(
                      child: Text(
                        'Preview will appear here',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    )
                  : kIsWeb
                  ? Image.memory(_cardImageBytes!, fit: BoxFit.cover)
                  : Image.memory(_cardImageBytes!, fit: BoxFit.cover),
            ),
          ),
          const SizedBox(height: 8),
          if (!_hasAttachment)
            Text(
              'Attachment is required before submit',
              style: TextStyle(color: Colors.red.shade700, fontSize: 12),
            ),
        ],
      ),
    );
  }

  Widget _footerBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border(top: BorderSide(color: Theme.of(context).dividerColor)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Checkbox(
              value: _agree,
              onChanged: (v) => setState(() => _agree = v ?? false),
            ),
            const SizedBox(width: 6),
            const Expanded(child: Text('I confirm details are correct.')),
            TextButton.icon(
              onPressed: _saveDraft,
              icon: const Icon(Icons.save_outlined),
              label: const Text('Save Draft'),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: _cancel,
              icon: const Icon(Icons.cancel_outlined),
              label: const Text('Cancel'),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: _submitLoading || !_canSubmit ? null : _submit,
              icon: _submitLoading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send),
              label: const Text('Submit'),
            ),
          ],
        ),
      ),
    );
  }

  // Utility for responsive Wrap sizing
  Widget _w(double max, Widget child) => ConstrainedBox(
    constraints: BoxConstraints.tightFor(width: max),
    child: child,
  );

  Widget _dateField(String label, String value, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          child: Text(value.isEmpty ? 'Select date' : value),
        ),
      ),
    );
  }
}
