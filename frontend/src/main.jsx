import { useEffect, useState } from 'react';
import { createRoot } from 'react-dom/client';
import './style.css';

function App() {
  const [items, setItems] = useState([]);
  const [title, setTitle] = useState('');
  const [error, setError] = useState('');

  const load = () => fetch('/api/items')
    .then(r => { if (!r.ok) throw 0; return r.json(); })
    .then(d => { setItems(d); setError(''); })
    .catch(() => setError('Could not load tasks. Reload to try again.'));
  useEffect(() => { load(); }, []);

  async function add(e) {
    e.preventDefault();
    if (!title.trim()) return;
    try {
      const r = await fetch('/api/items', { method: 'POST',
        headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ title }) });
      if (!r.ok) throw 0;
      setTitle('');
      load();
    } catch { setError('Could not add the task. Try again.'); }
  }

  return (
    <main>
      <h1>Task board</h1>
      <form onSubmit={add}>
        <input aria-label="New task" placeholder="New task" value={title} onChange={e => setTitle(e.target.value)} />
        <button>Add task</button>
      </form>
      {error && <p role="alert">{error}</p>}
      <ul>{items.map(i => <li key={i.id}>{i.title}</li>)}</ul>
    </main>
  );
}
createRoot(document.getElementById('root')).render(<App />);
