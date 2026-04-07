import 'package:android_tv_remote_package/services/connection_service.dart';
import 'package:flutter/material.dart';

import 'services/discovery_service_multicast.dart';
import 'models/tv_device.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({Key? key}) : super(key: key);

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final discoveryService = TVDiscoveryService();
  final connectionService = TVConnectionService();
  List<TVDevice> devices = [];
  bool isDiscovering = false;
  String statusMessage = 'Ready to discover devices';

  Future<void> discoverDevices() async {
    setState(() {
      isDiscovering = true;
      statusMessage = 'Discovering devices...';
    });

    try {
      devices = await discoveryService.discoverDevices(timeoutSeconds: 10);

      setState(() {
        isDiscovering = false;
        statusMessage = devices.isEmpty
            ? 'No devices found. Make sure TV is on same network.'
            : 'Found ${devices.length} device(s)';
      });

      print('✅ Discovery complete. Found ${devices.length} devices.');
    } catch (e) {
      setState(() {
        isDiscovering = false;
        statusMessage = 'Error: $e';
      });
      print('❌ Discovery error: $e');
    }
  }

  Future<void> connectToDevice(TVDevice device) async {
    print('🔗 Connecting to ${device.name}...');
    
    bool connected = await connectionService.connect(device);

    if (connected) {
      setState(() {
        statusMessage = '✅ Connected to ${device.name}';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Connected to ${device.name} at ${device.ipAddress}:${device.port}'),
          backgroundColor: Colors.green,
        ),
      );
      
      // Navigate to remote screen
      if (mounted) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => RemoteControlScreen(device: device),
          ),
        );
      }
    } else {
      setState(() {
        statusMessage = '❌ Failed to connect to ${device.name}';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to connect to ${device.name}'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Android TV Remote',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        useMaterial3: true,
      ),
      home: Scaffold(
        appBar: AppBar(
          title: const Text('Android TV Remote'),
          backgroundColor: Colors.blueAccent,
          elevation: 0,
        ),
        body: Column(
          children: [
            // Status bar
            Container(
              color: Colors.blueAccent,
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      statusMessage,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  if (isDiscovering)
                    const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                        strokeWidth: 2,
                      ),
                    ),
                ],
              ),
            ),
            
            // Discovery button
            Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: isDiscovering ? null : discoverDevices,
                  icon: const Icon(Icons.search),
                  label: Text(isDiscovering ? 'Discovering...' : 'Discover Devices'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blueAccent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    disabledBackgroundColor: Colors.grey,
                  ),
                ),
              ),
            ),
            
            // Devices list
            Expanded(
              child: devices.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.tv,
                            size: 64,
                            color: Colors.grey[400],
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'No devices discovered',
                            style: TextStyle(
                              fontSize: 18,
                              color: Colors.grey[600],
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Press "Discover Devices" to search',
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.grey[500],
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      itemCount: devices.length,
                      itemBuilder: (context, index) {
                        final device = devices[index];
                        return Card(
                          margin: const EdgeInsets.symmetric(vertical: 8),
                          elevation: 2,
                          child: ListTile(
                            leading: Icon(
                              Icons.tv,
                              color: Colors.blueAccent,
                              size: 32,
                            ),
                            title: Text(
                              device.name,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            subtitle: Text(
                              '${device.ipAddress}:${device.port}',
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.grey[600],
                              ),
                            ),
                            trailing: Icon(
                              Icons.arrow_forward_ios,
                              color: Colors.grey[400],
                              size: 18,
                            ),
                            onTap: () => connectToDevice(device),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    discoveryService.dispose();
    connectionService.disconnect();
    super.dispose();
  }
}

class RemoteControlScreen extends StatefulWidget {
  final TVDevice device;

  const RemoteControlScreen({Key? key, required this.device}) : super(key: key);

  @override
  State<RemoteControlScreen> createState() => _RemoteControlScreenState();
}

class _RemoteControlScreenState extends State<RemoteControlScreen> {
  final connectionService = TVConnectionService();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.device.name),
        backgroundColor: Colors.blueAccent,
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              'Connected to: ${widget.device.ipAddress}:${widget.device.port}',
              style: const TextStyle(
                fontSize: 16,
                color: Colors.grey,
              ),
            ),
            const SizedBox(height: 32),
            
            // D-Pad Controls
            Column(
              children: [
                IconButton(
                  icon: const Icon(Icons.arrow_upward),
                  iconSize: 48,
                  onPressed: () => print('Up button pressed'),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back),
                      iconSize: 48,
                      onPressed: () => print('Left button pressed'),
                    ),
                    const SizedBox(width: 20),
                    CircleAvatar(
                      radius: 32,
                      backgroundColor: Colors.blueAccent,
                      child: IconButton(
                        icon: const Icon(Icons.check, color: Colors.white),
                        iconSize: 32,
                        onPressed: () => print('OK button pressed'),
                      ),
                    ),
                    const SizedBox(width: 20),
                    IconButton(
                      icon: const Icon(Icons.arrow_forward),
                      iconSize: 48,
                      onPressed: () => print('Right button pressed'),
                    ),
                  ],
                ),
                IconButton(
                  icon: const Icon(Icons.arrow_downward),
                  iconSize: 48,
                  onPressed: () => print('Down button pressed'),
                ),
              ],
            ),
            
            const SizedBox(height: 32),
            
            // Control Buttons
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ElevatedButton.icon(
                  onPressed: () => print('Home pressed'),
                  icon: const Icon(Icons.home),
                  label: const Text('Home'),
                ),
                const SizedBox(width: 16),
                ElevatedButton.icon(
                  onPressed: () => print('Back pressed'),
                  icon: const Icon(Icons.arrow_back),
                  label: const Text('Back'),
                ),
              ],
            ),
            
            const SizedBox(height: 16),
            
            // Volume Controls
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  icon: const Icon(Icons.volume_up),
                  onPressed: () => print('Volume up'),
                ),
                const SizedBox(width: 20),
                IconButton(
                  icon: const Icon(Icons.volume_mute),
                  onPressed: () => print('Volume mute'),
                ),
                const SizedBox(width: 20),
                IconButton(
                  icon: const Icon(Icons.volume_down),
                  onPressed: () => print('Volume down'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    connectionService.disconnect();
    super.dispose();
  }
}
