import { useEffect, useState } from 'react'
import { Link, useNavigate } from 'react-router-dom'
import {
  fetchLibrary, removeFromLibrary, updateLibraryState, updateLibraryRating, thumb,
  STATE_LABELS, type LibraryEntry,
} from '../api'

type LibraryFilter = 'all' | LibraryEntry['state']

export default function Library() {
  const [items, setItems] = useState<LibraryEntry[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState('')
  const [filter, setFilter] = useState<LibraryFilter>('all')
  const navigate = useNavigate()

  useEffect(() => {
    fetchLibrary()
      .then(setItems)
      .catch((e) => {
        if (e.message === 'UNAUTHORIZED') navigate('/login')
        else setError(e.message)
      })
      .finally(() => setLoading(false))
  }, [navigate])

  async function changeState(id: number, state: LibraryEntry['state']) {
    await updateLibraryState(id, state)
    setItems((prev) => prev.map((i) => (i.id === id ? { ...i, state } : i)))
  }

  async function changeRating(id: number, rating: number | null) {
    await updateLibraryRating(id, rating)
    setItems((prev) => prev.map((i) => (i.id === id ? { ...i, rating } : i)))
  }

  async function remove(id: number) {
    await removeFromLibrary(id)
    setItems((prev) => prev.filter((i) => i.id !== id))
  }

  // Statystyki biblioteki
  const total = items.length
  const playing = items.filter((i) => i.state === 'playing').length
  const completed = items.filter((i) => i.state === 'completed').length
  const dropped = items.filter((i) => i.state === 'dropped').length

  const progress = total > 0 ? Math.round((completed / total) * 100) : 0

  const stats = [
    { id: 'all', icon: '📚', label: 'Wszystkie gry', count: total },
    { id: 'playing', icon: '🎮', label: 'Gram', count: playing },
    { id: 'completed', icon: '✓', label: 'Ukończone', count: completed },
    { id: 'dropped', icon: '✕', label: 'Porzucone', count: dropped },
  ]

  // Filtry biblioteki
  const filters: { id: LibraryFilter; label: string; count: number }[] = [
    { id: 'all', label: 'Wszystkie', count: total },
    { id: 'playing', label: 'Gram', count: playing },
    { id: 'completed', label: 'Ukończone', count: completed },
    { id: 'dropped', label: 'Porzucone', count: dropped },
  ]

  const filteredItems = filter === 'all'
    ? items
    : items.filter((i) => i.state === filter)

  return (
    <main className="container">
      <Link to="/" className="back">← Moja biblioteka</Link>

      {error && <p className="error">{error}</p>}
      {loading && <p className="muted">Ładowanie…</p>}

      {!loading && !error && (
        <>
          {/* Statystyki biblioteki */}
          <div className="library-stats">
            {stats.map((s) => (
              <div key={s.id} className={`library-stat ${s.id}`}>
                <span className="library-stat-icon">{s.icon}</span>
                <strong className="library-stat-count">{s.count}</strong>
                <span className="library-stat-label">{s.label}</span>
              </div>
            ))}
          </div>

          {/* Pasek postępu kolekcji */}
          <div className="library-progress">
            <div className="library-progress-head">
              <strong>Postęp kolekcji</strong>
              <span>{progress}%</span>
            </div>

            <div
              className="library-progress-track"
              role="progressbar"
              aria-label="Postęp kolekcji"
              aria-valuenow={progress}
              aria-valuemin={0}
              aria-valuemax={100}
            >
              <div
                className="library-progress-fill"
                style={{ width: `${progress}%` }}
              />
            </div>

            <span className="muted">
              Ukończono {completed} z {total} gier
            </span>
          </div>

          {/* Filtrowanie według statusów */}
          <div className="chips">
            {filters.map((f) => (
              <button
                key={f.id}
                type="button"
                className={`chip ${filter === f.id ? 'active' : ''}`}
                onClick={() => setFilter(f.id)}
                aria-pressed={filter === f.id}
              >
                {f.label} ({f.count})
              </button>
            ))}
          </div>
        </>
      )}

      {!loading && items.length === 0 && !error && (
        <p className="muted">
          Nie masz jeszcze żadnych gier.{' '}
          <Link to="/odkrywaj"><u>Przeglądaj katalog</u></Link>
        </p>
      )}

      {!loading && !error && items.length > 0 && filteredItems.length === 0 && (
        <div className="library-empty">
          <span>🎮</span>
          <p>Nie masz żadnych gier w tej kategorii.</p>
        </div>
      )}

      <div className="grid">
        {filteredItems.map((i) => (
          <article key={i.id} className="card">
            <img src={thumb(i.game, i.game_cover_url)} alt={i.game_name} loading="lazy" />
            <strong>{i.game_name}</strong>
            <div className="muted">Premiera: {i.game_release_date}</div>

            <select
              value={i.state}
              onChange={(e) => changeState(i.id, e.target.value as LibraryEntry['state'])}
            >
              {Object.entries(STATE_LABELS).map(([v, label]) => (
                <option key={v} value={v}>{label}</option>
              ))}
            </select>

            <select
              value={i.rating ?? ''}
              onChange={(e) => changeRating(i.id, e.target.value ? Number(e.target.value) : null)}
            >
              <option value="">Bez oceny</option>
              {Array.from({ length: 10 }, (_, n) => n + 1).map((n) => (
                <option key={n} value={n}>{n}/10</option>
              ))}
            </select>

            <button className="btn-small danger" onClick={() => remove(i.id)}>
              Usuń
            </button>
          </article>
        ))}
      </div>
    </main>
  )
}