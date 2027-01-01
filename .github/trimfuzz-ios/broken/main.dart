import 'package:flutter/material.dart';

// The Flutter example with a bug on purpose: Pay throws once two things are in the cart.
void main() => runApp(const MaterialApp(home: Cart()));

class Cart extends StatefulWidget {
  const Cart({super.key});

  @override
  State<Cart> createState() => _CartState();
}

class _CartState extends State<Cart> {
  final List<int> items = [];

  void pay() {
    if (items.length >= 2) debugPrint('${items[items.length]}');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Text('In the cart: ${items.length}'),
              const TextField(decoration: InputDecoration(labelText: 'Note')),
              ElevatedButton(onPressed: () => setState(() => items.add(1)), child: const Text('Add')),
              ElevatedButton(onPressed: () => setState(items.clear), child: const Text('Clear')),
              ElevatedButton(onPressed: pay, child: const Text('Pay')),
            ],
          ),
        ),
      ),
    );
  }
}
