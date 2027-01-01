import { useState } from 'react';
import { Button, Text, TextInput, View } from 'react-native';

// The React Native example with a bug on purpose: Pay throws once two things are in the cart.
function pay(items: number[]) {
  const last = items.length >= 2 ? items.find(i => i > 99) : 0;
  return last!.toFixed(2);
}

export default function App() {
  const [items, setItems] = useState<number[]>([]);
  const [note, setNote] = useState('');
  return (
    <View style={{ paddingTop: 120, padding: 24, gap: 24 }}>
      <Text>In the cart: {items.length}</Text>
      <TextInput
        accessibilityLabel="Note"
        placeholder="Note"
        value={note}
        onChangeText={setNote}
      />
      <Button title="Add" onPress={() => setItems([...items, items.length])} />
      <Button title="Clear" onPress={() => setItems([])} />
      <Button title="Pay" onPress={() => pay(items)} />
    </View>
  );
}
