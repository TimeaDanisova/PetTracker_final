import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/api_client.dart';
import '../../core/app_config.dart';

class ShareManagementScreen extends StatefulWidget {
  const ShareManagementScreen({
    super.key,
    required this.deviceId,
    required this.deviceName,
    required this.onViewerLeft,
  });

  final int deviceId;
  final String deviceName;
  final VoidCallback onViewerLeft;

  @override
  State<ShareManagementScreen> createState() => _ShareManagementScreenState();
}

class _ShareManagementScreenState extends State<ShareManagementScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _shares = [];

  Future<ApiClient> _api() async {
    const storage = FlutterSecureStorage();
    return ApiClient(AppConfig.baseUrl, storage);
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final api = await _api();
      final res = await api.dio.get('/devices/${widget.deviceId}/shares');
      final list = (res.data as List).cast<dynamic>();
      setState(() {
        _shares = list.map((e) => (e as Map<String, dynamic>)).toList();
      });
    } catch (_) {
      setState(() {
        _error = 'Nepodarilo sa načítať zdieľania.';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addShare() async {
    final emailCtrl = TextEditingController();
    String role = 'viewer';

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Zdieľať obojok'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email',
                  prefixIcon: Icon(Icons.email_outlined),
                ),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: role,
                isExpanded: true,
                items: const [
                  DropdownMenuItem(value: 'viewer', child: Text('Viewer (iba čítanie)')),
                  DropdownMenuItem(value: 'editor', child: Text('Editor (môže meniť)')),
                ],
                onChanged: (v) => role = v ?? 'viewer',
                decoration: const InputDecoration(
                  labelText: 'Rola',
                  prefixIcon: Icon(Icons.admin_panel_settings_outlined),
                ),
              )
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Zrušiť')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Pridať')),
        ],
      ),
    );

    if (ok != true) return;

    try {
      final api = await _api();
      await api.dio.post('/devices/${widget.deviceId}/shares', data: {
        'email': emailCtrl.text.trim(),
        'role': role,
      });
      await _load();
    } catch (e) {
      String msg = 'Nepodarilo sa pridať zdieľanie.';
      if (e is DioException && e.response?.statusCode == 404) {
        msg = 'Používateľ s týmto emailom neexistuje.';
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  Future<void> _changeRole(int userId, String role) async {
    try {
      final api = await _api();
      await api.dio.patch('/devices/${widget.deviceId}/shares/$userId', data: {'role': role});
      await _load();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Nepodarilo sa zmeniť rolu.')));
    }
  }

  Future<void> _removeShare(int userId) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Odstrániť zdieľanie?'),
        content: const Text('Používateľ stratí prístup k obojku.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Nie')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Áno')),
        ],
      ),
    );
    if (ok != true) return;

    try {
      final api = await _api();
      await api.dio.delete('/devices/${widget.deviceId}/shares/$userId');
      await _load();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Nepodarilo sa odstrániť zdieľanie.')));
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Zdieľanie', style: TextStyle(fontWeight: FontWeight.w700)),
            Text(
              widget.deviceName,
              style: const TextStyle(fontSize: 12, color: Colors.black54, fontWeight: FontWeight.w600),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addShare,
        icon: const Icon(Icons.person_add),
        label: const Text('Pridať'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: _shares.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, i) {
                    final s = _shares[i];
                    final id = s['id'] as int;
                    final name = (s['name'] ?? '').toString();
                    final email = (s['email'] ?? '').toString();
                    final role = (s['role'] ?? 'viewer').toString();

                    return Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: const [
                          BoxShadow(blurRadius: 10, offset: Offset(0, 4), color: Color(0x14000000)),
                        ],
                      ),
                      child: Row(
                        children: [
                          const CircleAvatar(child: Icon(Icons.person)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(name.isEmpty ? email : name,
                                    style: const TextStyle(fontWeight: FontWeight.w700)),
                                const SizedBox(height: 2),
                                Text(email, style: const TextStyle(color: Colors.black54)),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          DropdownButton<String>(
                            value: role,
                            items: const [
                              DropdownMenuItem(value: 'viewer', child: Text('viewer')),
                              DropdownMenuItem(value: 'editor', child: Text('editor')),
                            ],
                            onChanged: (v) {
                              if (v != null) _changeRole(id, v);
                            },
                          ),
                          IconButton(
                            icon: const Icon(Icons.close, color: Colors.redAccent),
                            onPressed: () => _removeShare(id),
                          ),
                        ],
                      ),
                    );
                  },
                ),
    );
  }
}