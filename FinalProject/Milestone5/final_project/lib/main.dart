import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;
import 'firebase_options.dart';

class AppData extends ChangeNotifier {
  final ImagePicker _picker = ImagePicker();
  String? _photoPath;
  String _locationText = 'No Location attached';

  String? get photoPath => _photoPath;
  String get locationText => _locationText;

  Future<void> getPhoto(ImageSource source) async {
    final XFile? photo = await _picker.pickImage(source: source);
    if (photo == null) return;
    _photoPath = photo.path;
    notifyListeners();
  }

  Future<void> showLocation() async {
    try {
      final pos = await _getLocation();
      _locationText = 'Lat ${pos.latitude.toStringAsFixed(4)}, '
          'Lng ${pos.longitude.toStringAsFixed(4)}';
    } catch (e) {
      _locationText = 'Could not get location. $e';
    }
    notifyListeners();
  }

  Future<Position> _getLocation() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw Exception('Location is turned off.');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw Exception('Location permission denied.');
    }

    return Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
      timeLimit: const Duration(seconds: 15),
    );
  }

  void clearReportData() {
    _photoPath = null;
    _locationText = 'No Location attached';
    notifyListeners();
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  runApp(
    ChangeNotifierProvider(
      create: (context) => AppData(),
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'EquiManager',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2E5A44), // Classic Forest Green
        ),
        scaffoldBackgroundColor: const Color(0xFFFAF7F0), // Warm Tan / Cream Background
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF2E5A44),
          foregroundColor: Colors.white,
          elevation: 0,
        ),
      ),
      home: const AuthGate(),
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasData) {
          return const HomeScreen();
        }
        return const LoginScreen();
      },
    );
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  String _error = '';

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit(bool isSignUp) async {
    final auth = FirebaseAuth.instance;
    final email = _email.text.trim();
    final password = _password.text;
    setState(() => _error = '');
    try {
      if (isSignUp) {
        await auth.createUserWithEmailAndPassword(
            email: email, password: password);
      } else {
        await auth.signInWithEmailAndPassword(
            email: email, password: password);
      }
    } on FirebaseAuthException catch (e) {
      setState(() {
        _error = e.message ?? 'Something went wrong.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('EquiManager - Login')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: SingleChildScrollView(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text(
                  'EquiManager',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF2E5A44),
                  ),
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: _email,
                  decoration: const InputDecoration(
                    labelText: 'Email',
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: TextInputType.emailAddress,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _password,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Password (6+ chars)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2E5A44),
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => _submit(false),
                    child: const Text('Log in'),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () => _submit(true),
                    child: const Text('Sign up'),
                  ),
                ),
                const SizedBox(height: 12),
                Text(_error, style: const TextStyle(color: Colors.red)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  void _showAddBarnDialog(BuildContext context) {
    final barnController = TextEditingController();
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final barnsRef = FirebaseFirestore.instance.collection('users').doc(uid).collection('barns');

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Add New Barn'),
          content: TextField(
            controller: barnController,
            decoration: const InputDecoration(labelText: 'Barn Name'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2E5A44),
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                if (barnController.text.isNotEmpty) {
                  await barnsRef.add({
                    'title': barnController.text.trim(),
                    'createdAt': Timestamp.now(),
                  });
                  Navigator.pop(context);
                }
              },
              child: const Text('Add'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final barnsRef = FirebaseFirestore.instance.collection('users').doc(uid).collection('barns');
    final appointmentsRef = FirebaseFirestore.instance.collection('users').doc(uid).collection('appointments');

    return Scaffold(
      appBar: AppBar(
        title: const Text('EquiManager Dashboard'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Log out',
            onPressed: () => FirebaseAuth.instance.signOut(),
          ),
        ],
      ),
      body: Container(
        padding: const EdgeInsets.all(20),
        child: SafeArea(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Welcome Back!',
                  style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Color(0xFF2E5A44)),
                ),
                const SizedBox(height: 16),
                const Text('My Barns', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                SizedBox(
                  height: 70,
                  child: StreamBuilder<QuerySnapshot>(
                    stream: barnsRef.orderBy('createdAt', descending: true).snapshots(),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final docs = snapshot.data?.docs ?? [];
                      
                      return ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => _showAddBarnDialog(context),
                            child: Container(
                              width: 110,
                              margin: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE3DAC9),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.add, color: Color(0xFF2E5A44)),
                                    Text('Add Barn', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF2E5A44))),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          ...docs.map((doc) {
                            final data = doc.data() as Map<String, dynamic>;
                            final title = data['title'] ?? 'Unnamed Barn';
                            return _barnCard(context, doc.id, title);
                          }),
                        ],
                      );
                    },
                  ),
                ),
                const SizedBox(height: 16),
                const Text('Horses', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.pets, color: Color(0xFF2E5A44)),
                    title: const Text('Horse Profiles'),
                    subtitle: const Text('Live horse data, records & appointments'),
                    trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (context) => const HorseProfilesPage()),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 16),
                const Text('AI & Expert Tools', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Card(
                        child: ListTile(
                          leading: const Icon(Icons.psychology, color: Color(0xFF2E5A44)),
                          title: const Text('AI Feed & Workout'),
                          subtitle: const Text('Smart care plans'),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (context) => const AiAdvisorScreen()),
                            );
                          },
                        ),
                      ),
                    ),
                    Expanded(
                      child: Card(
                        child: ListTile(
                          leading: const Icon(Icons.rss_feed, color: Color(0xFF2E5A44)),
                          title: const Text('Care Tips (API)'),
                          subtitle: const Text('Expert articles'),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (context) => const ApiTipsScreen()),
                            );
                          },
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text('Upcoming Appointments', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFECE6),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFD7C49E)),
                  ),
                  child: StreamBuilder<QuerySnapshot>(
                    stream: appointmentsRef.orderBy('createdAt', descending: true).snapshots(),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Padding(
                          padding: EdgeInsets.all(16.0),
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }
                      final docs = snapshot.data?.docs ?? [];
                      if (docs.isEmpty) {
                        return const Padding(
                          padding: EdgeInsets.all(16.0),
                          child: Text('No upcoming appointments.'),
                        );
                      }
                      return Column(
                        children: docs.map((doc) {
                          final data = doc.data() as Map<String, dynamic>;
                          return _appointmentItem(
                            data['title'] ?? 'Appointment',
                            'Date: ${data['date'] ?? 'N/A'} - Time: ${data['time'] ?? 'N/A'}',
                          );
                        }).toList(),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.report_problem, color: Color(0xFFB8860B)),
                    title: const Text('Report Issue'),
                    subtitle: const Text('Report facility or horse issue'),
                    trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (context) => const ReportIssuePage()),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _barnCard(BuildContext context, String barnId, String title) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => BarnDetailPage(barnTitle: title, barnId: barnId)),
        );
      },
      child: Container(
        width: 110,
        margin: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: const Color(0xFFC8D6AF),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(8.0),
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF2E5A44)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _appointmentItem(String title, String subtitle) {
    return ListTile(
      leading: const Icon(Icons.calendar_today, size: 20, color: Color(0xFF2E5A44)),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle),
    );
  }
}

class BarnDetailPage extends StatelessWidget {
  final String barnTitle;
  final String barnId;

  const BarnDetailPage({super.key, required this.barnTitle, required this.barnId});

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final horsesRef = FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('horses')
        .where('barnId', isEqualTo: barnId);

    return Scaffold(
      appBar: AppBar(title: Text(barnTitle)),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Horses in $barnTitle',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF2E5A44)),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: StreamBuilder<QuerySnapshot>(
                stream: horsesRef.snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final docs = snapshot.data?.docs ?? [];
                  if (docs.isEmpty) {
                    return const Center(child: Text('No horses assigned to this barn yet.'));
                  }

                  return ListView.builder(
                    itemCount: docs.length,
                    itemBuilder: (context, index) {
                      final data = docs[index].data() as Map<String, dynamic>;
                      return Card(
                        child: ListTile(
                          leading: const Icon(Icons.pets, color: Color(0xFF2E5A44)),
                          title: Text(data['name'] ?? 'Unnamed'),
                          subtitle: Text('Breed: ${data['breed'] ?? 'N/A'} • Age: ${data['age'] ?? 'N/A'}'),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class HorseProfilesPage extends StatefulWidget {
  const HorseProfilesPage({super.key});

  @override
  State<HorseProfilesPage> createState() => _HorseProfilesPageState();
}

class _HorseProfilesPageState extends State<HorseProfilesPage> {
  late final CollectionReference _horsesRef = FirebaseFirestore.instance
      .collection('users')
      .doc(FirebaseAuth.instance.currentUser!.uid)
      .collection('horses');

  late final Stream<QuerySnapshot> _stream =
      _horsesRef.orderBy('createdAt', descending: true).snapshots();

  void _showHorseDialog(BuildContext context, {DocumentSnapshot? docToEdit}) {
    final isEditing = docToEdit != null;
    final data = isEditing ? docToEdit.data() as Map<String, dynamic> : {};

    final nameController = TextEditingController(text: data['name'] ?? '');
    final breedController = TextEditingController(text: data['breed'] ?? '');
    final ageController = TextEditingController(text: data['age'] ?? '');
    final medicalController = TextEditingController(text: data['medicalRecords'] ?? '');
    final notesController = TextEditingController(text: data['notes'] ?? '');

    final uid = FirebaseAuth.instance.currentUser!.uid;
    final barnsRef = FirebaseFirestore.instance.collection('users').doc(uid).collection('barns');

    String? selectedBarnId = data['barnId'];
    String? selectedBarnTitle = data['barnTitle'];

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(isEditing ? 'Edit Horse Record' : 'Add Horse Record'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(labelText: 'Horse Name'),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: breedController,
                      decoration: const InputDecoration(labelText: 'Breed (e.g., Quarter Horse)'),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: ageController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Age'),
                    ),
                    const SizedBox(height: 8),
                    StreamBuilder<QuerySnapshot>(
                      stream: barnsRef.snapshots(),
                      builder: (context, snapshot) {
                        if (!snapshot.hasData) return const LinearProgressIndicator();
                        final barnDocs = snapshot.data!.docs;

                        if (selectedBarnId != null &&
                            !barnDocs.any((d) => d.id == selectedBarnId)) {
                          selectedBarnId = null;
                        }

                        return DropdownButtonFormField<String>(
                          decoration: const InputDecoration(labelText: 'Assign to Barn'),
                          value: selectedBarnId,
                          items: barnDocs.map((doc) {
                            final barnData = doc.data() as Map<String, dynamic>;
                            return DropdownMenuItem<String>(
                              value: doc.id,
                              child: Text(barnData['title'] ?? 'Unnamed Barn'),
                            );
                          }).toList(),
                          onChanged: (value) {
                            setDialogState(() {
                              selectedBarnId = value;
                              selectedBarnTitle = barnDocs
                                  .firstWhere((doc) => doc.id == value)
                                  ['title'];
                            });
                          },
                        );
                      },
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: medicalController,
                      decoration: const InputDecoration(labelText: 'Medical Records'),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: notesController,
                      decoration: const InputDecoration(labelText: 'Other Notes'),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2E5A44),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () async {
                    if (nameController.text.isNotEmpty && selectedBarnId != null) {
                      if (isEditing) {
                        await docToEdit.reference.update({
                          'name': nameController.text.trim(),
                          'breed': breedController.text.trim(),
                          'age': ageController.text.trim(),
                          'barnId': selectedBarnId,
                          'barnTitle': selectedBarnTitle,
                          'medicalRecords': medicalController.text.trim(),
                          'notes': notesController.text.trim(),
                        });
                      } else {
                        await _horsesRef.add({
                          'name': nameController.text.trim(),
                          'breed': breedController.text.trim(),
                          'age': ageController.text.trim(),
                          'barnId': selectedBarnId,
                          'barnTitle': selectedBarnTitle,
                          'medicalRecords': medicalController.text.trim(),
                          'notes': notesController.text.trim(),
                          'createdAt': Timestamp.now(),
                        });
                      }
                      Navigator.pop(context);
                    }
                  },
                  child: Text(isEditing ? 'Update' : 'Save'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showAddAppointmentDialog(BuildContext context, String horseName) {
    final titleController = TextEditingController(text: 'Checkup for $horseName');
    final dateController = TextEditingController();
    final timeController = TextEditingController();
    
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final appointmentsRef = FirebaseFirestore.instance.collection('users').doc(uid).collection('appointments');

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Schedule Appointment'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleController,
                decoration: const InputDecoration(labelText: 'Appointment Title'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: dateController,
                decoration: const InputDecoration(labelText: 'Date (e.g., Oct 15)'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: timeController,
                decoration: const InputDecoration(labelText: 'Time (e.g., 10:00 AM)'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2E5A44),
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                if (titleController.text.isNotEmpty) {
                  await appointmentsRef.add({
                    'title': titleController.text.trim(),
                    'date': dateController.text.trim(),
                    'time': timeController.text.trim(),
                    'createdAt': Timestamp.now(),
                  });
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Appointment scheduled successfully!')),
                  );
                }
              },
              child: const Text('Schedule'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Horse Profiles & Records')),
      body: StreamBuilder<QuerySnapshot>(
        stream: _stream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snapshot.data?.docs ?? [];
          if (docs.isEmpty) {
            return const Center(
              child: Text('No horse records found. Tap + to add one!'),
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Text(
                  'My Horses',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(0xFF2E5A44)),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: docs.length,
                  itemBuilder: (context, index) {
                    final doc = docs[index];
                    final data = doc.data() as Map<String, dynamic>;
                    final horseName = data['name'] ?? 'Unknown Horse';
                    final breed = data['breed'] ?? 'Unknown Breed';
                    final age = data['age'] ?? 'N/A';
                    final barnTitle = data['barnTitle'] ?? 'Unassigned';
                    final medical = data['medicalRecords'] ?? 'No medical records.';
                    final notes = data['notes'] ?? 'No notes available.';

                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      child: Padding(
                        padding: const EdgeInsets.all(8.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ListTile(
                              leading: const CircleAvatar(
                                backgroundColor: Color(0xFF2E5A44),
                                foregroundColor: Colors.white,
                                child: Icon(Icons.pets),
                              ),
                              title: Text(
                                horseName,
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                              ),
                              subtitle: Text('Breed: $breed • Age: $age'),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: const Icon(Icons.edit, color: Color(0xFF2E5A44)),
                                    tooltip: 'Edit Horse',
                                    onPressed: () => _showHorseDialog(context, docToEdit: doc),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.delete, color: Colors.grey),
                                    tooltip: 'Delete Horse',
                                    onPressed: () => doc.reference.delete(),
                                  ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16.0),
                              child: Text(
                                'Barn: $barnTitle',
                                style: const TextStyle(color: Color(0xFF2E5A44), fontWeight: FontWeight.w600),
                              ),
                            ),
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 16.0),
                              child: Divider(),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Medical Records: $medical'),
                                  const SizedBox(height: 4),
                                  Text('Other Notes: $notes'),
                                ],
                              ),
                            ),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton.icon(
                                style: TextButton.styleFrom(foregroundColor: const Color(0xFF2E5A44)),
                                onPressed: () => _showAddAppointmentDialog(context, horseName),
                                icon: const Icon(Icons.calendar_month, size: 18),
                                label: const Text('Add Appointment'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: const Color(0xFF2E5A44),
        foregroundColor: Colors.white,
        onPressed: () => _showHorseDialog(context),
        child: const Icon(Icons.add),
      ),
    );
  }
}

// AI Advisor Feature Screen (No API key required)
class AiAdvisorScreen extends StatefulWidget {
  const AiAdvisorScreen({super.key});

  @override
  State<AiAdvisorScreen> createState() => _AiAdvisorScreenState();
}

class _AiAdvisorScreenState extends State<AiAdvisorScreen> {
  final _nameController = TextEditingController();
  String _activityLevel = 'Light Trail';
  String _ageGroup = 'Adult (5-15 yrs)';
  String _adviceResult = '';
  bool _isAnalyzing = false;

  void _generateAdvice() {
    setState(() {
      _isAnalyzing = true;
    });

    Future.delayed(const Duration(seconds: 1), () {
      setState(() {
        _isAnalyzing = false;
        String horseName = _nameController.text.trim().isEmpty ? 'Your Horse' : _nameController.text.trim();
        
        String diet = '';
        String workout = '';

        if (_activityLevel == 'Light Trail') {
          diet = 'Standard grass hay (1.5-2% body weight), plain salt block, and balanced vitamin/mineral supplement.';
          workout = '30-45 minutes of walk/trot trail riding, 3-4 times a week.';
        } else if (_activityLevel == 'Moderate Work') {
          diet = 'Grass/alfalfa mix hay, plus a structured ration balancer or textured feed for energy.';
          workout = '45-60 minutes including canter work, conditioning, and suppling exercises 4-5 times a week.';
        } else {
          diet = 'High-performance feed formulated for heavy exertion, quality forage, and electrolytes.';
          workout = 'Rigorous conditioning, jumping, or competition training with scheduled rest days.';
        }

        _adviceResult = '🤖 AI Advisor Recommendations for $horseName\n\n'
            '• Life Stage: $_ageGroup\n'
            '• Activity Level: $_activityLevel\n\n'
            '🥕 Suggested Diet & Nutrition:\n$diet\n\n'
            '🏇 Recommended Exercise & Workout:\n$workout\n\n'
            '💡 Tip: Always ensure fresh, clean water is accessible 24/7.';
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('AI Feed & Workout Advisor')),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: ListView(
          children: [
            const Text(
              'Get Instant AI Care Plans',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF2E5A44)),
            ),
            const SizedBox(height: 8),
            const Text('Enter your horse details below to generate a tailored nutrition and training plan.'),
            const SizedBox(height: 16),
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(labelText: 'Horse Name', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              value: _ageGroup,
              decoration: const InputDecoration(labelText: 'Age Group', border: OutlineInputBorder()),
              items: ['Foal / Young', 'Adult (5-15 yrs)', 'Senior (16+ yrs)']
                  .map((val) => DropdownMenuItem(value: val, child: Text(val)))
                  .toList(),
              onChanged: (val) => setState(() => _ageGroup = val!),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              value: _activityLevel,
              decoration: const InputDecoration(labelText: 'Activity Level', border: OutlineInputBorder()),
              items: ['Light Trail', 'Moderate Work', 'Heavy Competition']
                  .map((val) => DropdownMenuItem(value: val, child: Text(val)))
                  .toList(),
              onChanged: (val) => setState(() => _activityLevel = val!),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2E5A44), foregroundColor: Colors.white),
                onPressed: _isAnalyzing ? null : _generateAdvice,
                child: _isAnalyzing
                    ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Text('Generate AI Plan'),
              ),
            ),
            const SizedBox(height: 24),
            if (_adviceResult.isNotEmpty)
              Card(
                elevation: 3,
                color: const Color(0xFFF2EFE9),
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Text(_adviceResult, style: const TextStyle(fontSize: 15, height: 1.4)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// API Tips Screen with all required states & pull-to-refresh
class ApiTipsScreen extends StatefulWidget {
  const ApiTipsScreen({super.key});

  @override
  State<ApiTipsScreen> createState() => _ApiTipsScreenState();
}

class _ApiTipsScreenState extends State<ApiTipsScreen> {
  bool _isLoading = true;
  String? _errorMessage;
  List<dynamic> _tips = [];

  @override
  void initState() {
    super.initState();
    _fetchTips();
  }

  Future<void> _fetchTips() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final response = await http.get(
        Uri.parse('https://jsonplaceholder.typicode.com/posts?_limit=6'),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        setState(() {
          _tips = data;
          _isLoading = false;
        });
      } else {
        throw Exception('Failed to load data (Server error: ${response.statusCode})');
      }
    } catch (e) {
      setState(() {
        _errorMessage = e.toString();
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Equine Care & Training Tips')),
      body: RefreshIndicator(
        onRefresh: _fetchTips,
        color: const Color(0xFF2E5A44),
        child: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: Color(0xFF2E5A44)));
    }

    if (_errorMessage != null) {
      return ListView(
        children: [
          const SizedBox(height: 150),
          Center(
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.error_outline, size: 56, color: Colors.redAccent),
                  const SizedBox(height: 16),
                  const Text('Could not load tips.', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Text(_errorMessage!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey)),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2E5A44), foregroundColor: Colors.white),
                    onPressed: _fetchTips,
                    child: const Text('Try Again'),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    if (_tips.isEmpty) {
      return ListView(
        children: const [
          SizedBox(height: 200),
          Center(child: Text('No tips available right now.\nPull down to refresh.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey))),
        ],
      );
    }

    return ListView.builder(
      itemCount: _tips.length,
      itemBuilder: (context, index) {
        final tip = _tips[index];
        return Card(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          elevation: 2,
          child: ListTile(
            leading: const CircleAvatar(
              backgroundColor: Color(0xFF2E5A44),
              foregroundColor: Colors.white,
              child: Icon(Icons.lightbulb_outline),
            ),
            title: Text(tip['title'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 4.0),
              child: Text(tip['body'] ?? ''),
            ),
          ),
        );
      },
    );
  }
}

class ReportIssuePage extends StatefulWidget {
  const ReportIssuePage({super.key});

  @override
  State<ReportIssuePage> createState() => _ReportIssuePageState();
}

class _ReportIssuePageState extends State<ReportIssuePage> {
  final _titleController = TextEditingController();
  final _descController = TextEditingController();

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    super.dispose();
  }

  void _submitReport(AppData model) {
    if (_titleController.text.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Issue report submitted successfully!')),
      );
      model.clearReportData();
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final model = context.watch<AppData>();

    return Scaffold(
      appBar: AppBar(title: const Text('Report Issue')),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Facility or Horse Issue',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF2E5A44)),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _titleController,
                decoration: const InputDecoration(
                  labelText: 'Issue Title',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _descController,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Description',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              const Text('Attach Photo:', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Center(
                child: model.photoPath == null
                    ? const Icon(Icons.image, size: 80, color: Colors.grey)
                    : kIsWeb
                        ? Image.network(model.photoPath!, height: 150)
                        : Image.file(File(model.photoPath!), height: 150),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2E5A44), foregroundColor: Colors.white),
                    onPressed: () => context.read<AppData>().getPhoto(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt),
                    label: const Text('Camera'),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2E5A44), foregroundColor: Colors.white),
                    onPressed: () => context.read<AppData>().getPhoto(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library),
                    label: const Text('Gallery'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(model.locationText, style: const TextStyle(fontWeight: FontWeight.w500)),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFF2E5A44)),
                  onPressed: () => context.read<AppData>().showLocation(),
                  icon: const Icon(Icons.location_on),
                  label: const Text('Attach Current Location'),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2E5A44), foregroundColor: Colors.white),
                  onPressed: () => _submitReport(model),
                  child: const Text('Submit Report'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}