import 'dart:convert';
import 'dart:io';

import 'package:csv/csv.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';

void main() {
  runApp(const VoterSlipApp());
}

class VoterSlipApp extends StatelessWidget {
  const VoterSlipApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Offline Voter Slip',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.green),
        useMaterial3: true,
      ),
      home: const VoterSlipHomePage(),
    );
  }
}

class VoterSlipHomePage extends StatefulWidget {
  const VoterSlipHomePage({super.key});

  @override
  State<VoterSlipHomePage> createState() => _VoterSlipHomePageState();
}

class _VoterSlipHomePageState extends State<VoterSlipHomePage> {
  final TextEditingController _candidateController = TextEditingController();
  final TextEditingController _symbolController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();

  List<BluetoothInfo> _devices = [];
  String? _selectedMac;
  bool _isConnected = false;

  List<List<String>> _voters = [];
  List<List<String>> _filteredVoters = [];
  String _status = 'অফলাইন মোড প্রস্তুত। CSV ফাইল লোড করুন।';

  @override
  void dispose() {
    _candidateController.dispose();
    _symbolController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadCsvFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv'],
      );
      if (result == null || result.files.single.path == null) return;

      final file = File(result.files.single.path!);
      final content = await file.readAsString(encoding: utf8);
      final rows = const CsvToListConverter(shouldParseNumbers: false).convert(content);

      final parsed = rows
          .map((row) => row.map((cell) => cell.toString().trim()).toList())
          .where((row) => row.any((cell) => cell.isNotEmpty))
          .toList();

      setState(() {
        _voters = parsed;
        _filteredVoters = parsed;
        _status = 'CSV লোড হয়েছে: ${parsed.length} টি সারি';
      });
    } catch (e) {
      setState(() {
        _status = 'CSV পড়তে সমস্যা হয়েছে: $e';
      });
    }
  }

  void _filterVoters(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) {
      setState(() => _filteredVoters = _voters);
      return;
    }
    setState(() {
      _filteredVoters = _voters
          .where((row) => row.join(' ').toLowerCase().contains(q))
          .toList();
    });
  }

  Future<void> _scanBluetooth() async {
    try {
      final hasPerm = await PrintBluetoothThermal.permissionBluetooth;
      final isEnabled = await PrintBluetoothThermal.bluetoothEnabled;
      if (!hasPerm || !isEnabled) {
        setState(() => _status = 'Bluetooth চালু করুন ও অনুমতি দিন।');
        return;
      }

      final list = await PrintBluetoothThermal.pairedBluetooths;
      setState(() {
        _devices = list;
        _selectedMac = list.isNotEmpty ? list.first.macAdress : null;
        _status = list.isEmpty
            ? 'Paired প্রিন্টার পাওয়া যায়নি। Settings থেকে Pair করুন।'
            : '${list.length} টি প্রিন্টার পাওয়া গেছে।';
      });
    } catch (e) {
      setState(() => _status = 'Bluetooth স্ক্যান ব্যর্থ: $e');
    }
  }

  Future<void> _connectPrinter() async {
    if (_selectedMac == null) return;
    try {
      final ok = await PrintBluetoothThermal.connect(macPrinterAddress: _selectedMac!);
      setState(() {
        _isConnected = ok;
        _status = ok ? 'প্রিন্টার কানেক্ট হয়েছে।' : 'প্রিন্টারে কানেক্ট করা যায়নি।';
      });
    } catch (e) {
      setState(() => _status = 'কানেকশন এরর: $e');
    }
  }

  Future<void> _printSlip(List<String> row) async {
    try {
      final connected = await PrintBluetoothThermal.connectionStatus;
      if (!connected) {
        setState(() => _status = 'আগে Bluetooth প্রিন্টার কানেক্ট করুন।');
        return;
      }

      final candidate = _candidateController.text.trim();
      final symbol = _symbolController.text.trim();
      final details = row.join(' | ');

      final slip = StringBuffer()
        ..writeln('==============================')
        ..writeln('       VOTER SLIP')
        ..writeln('==============================')
        ..writeln('Candidate: $candidate')
        ..writeln('Symbol   : $symbol')
        ..writeln('------------------------------')
        ..writeln(details)
        ..writeln('==============================')
        ..writeln('\n\n');

      await PrintBluetoothThermal.writeBytes(utf8.encode(slip.toString()));
      setState(() => _
