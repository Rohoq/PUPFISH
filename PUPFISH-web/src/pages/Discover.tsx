import { useEffect, useState } from 'react'
import { Link, useNavigate } from 'react-router-dom'
import { addToLibrary, fetchGames, thumb, type Game, type GameSort, type GameOrder } from '../api'
import { fmt10 } from '../utils'

const SORTS: { id: GameSort; label: string }[] = [
  { id: 'critics', label: 'Krytyków IGDB' },
  { id: 'players', label: 'Graczy Pupfish' },
]

function Rating({ g, sort }: { g: Game; sort: GameSort }) {
  if (sort === 'players') {
    return g.community_rating != null ? (
      <div>
        🐟 Gracze {fmt10(g.community_rating)}/10{' '}
        <span className="muted">({g.community_rating_count})</span>
      </div>
    ) : (
      <div className="muted">🐟 Brak ocen graczy</div>
    )
  }
  return g.critic_rating != null ? (
    <div>⭐ Krytycy {g.critic_rating.toFixed(1)}/10</div>
  ) : null
}

export default function Discover() {
  const [q, setQ] = useState('')
  const [sort, setSort] = useState<GameSort>('critics')
  const [order, setOrder] = useState<GameOrder>('desc')
  const [games, setGames] = useState<Game[]>([])
  const [page, setPage] = useState(1)
  const [hasMore, setHasMore] = useState(false)
  const [error, setError] = useState('')
  const [info, setInfo] = useState('')
  const navigate = useNavigate()

  // nowe wyszukiwanie lub zmiana sortowania -> strona 1
  useEffect(() => {
    let cancelled = false

    const t = setTimeout(() => {
      fetchGames(q, 1, sort, order)
        .then((d) => {
          if (cancelled) return
          setGames(d.results)
          setPage(1)
          setHasMore(!!d.next)
          setError('')
        })
        .catch((e) => {
          if (!cancelled) setError(e.message)
        })
    }, 300)

    return () => {
      cancelled = true
      clearTimeout(t)
    }
  }, [q, sort, order])

  async function loadMore() {
    const next = page + 1
    try {
      const d = await fetchGames(q, next, sort, order)
      setGames((prev) => [...prev, ...d.results])
      setPage(next)
      setHasMore(!!d.next)
    } catch (e) {
      setError((e as Error).message)
    }
  }

  async function add(g: Game) {
    setInfo('')
    try {
      await addToLibrary(g.id)
      setInfo(`Dodano „${g.name}” do biblioteki`)
    } catch (e) {
      const msg = (e as Error).message
      if (msg === 'UNAUTHORIZED') navigate('/login')
      else setInfo(msg)
    }
  }

  return (
    <main className="container">
      <Link to="/" className="back">← Odkrywaj gry</Link>
      <p className="muted">Znajdź swoją następną grę</p>
      <input
        className="search"
        placeholder="Szukaj po nazwie"
        value={q}
        onChange={(e) => setQ(e.target.value)}
      />

      <div className="chips">
        <span className="muted" style={{ alignSelf: 'center' }}>
          Sortuj według ocen:
        </span>

        {SORTS.map((s) => (
          <button
            key={s.id}
            className={`chip ${sort === s.id ? 'active' : ''}`}
            onClick={() => setSort(s.id)}
          >
            {s.label}
          </button>
        ))}

        {/* Zmiana kierunku sortowania */}
        <button
          type="button"
          className={`sort-order ${order === 'asc' ? 'ascending' : ''}`}
          onClick={() =>
            setOrder((prev) => prev === 'desc' ? 'asc' : 'desc')
          }
          title={order === 'desc' ? 'Sortuj rosnąco' : 'Sortuj malejąco'}
          aria-label={order === 'desc' ? 'Sortuj rosnąco' : 'Sortuj malejąco'}
        >
          <span className="sort-triangle" />
        </button>
      </div>

      {error && <p className="error">{error}</p>}
      {info && <p className="muted">{info}</p>}

      <div className="grid">
        {games.map((g) => (
          <article key={g.id} className="card">
            <img src={thumb(g.id, g.cover_url)} alt={g.name} loading="lazy" />
            <strong>{g.name}</strong>
            <div className="muted">Premiera: {g.release_date}</div>
            <Rating g={g} sort={sort} />
            <button className="btn-small" onClick={() => add(g)}>
              + Do biblioteki
            </button>
          </article>
        ))}
      </div>

      {hasMore && (
        <button className="btn-small" style={{ marginTop: 24 }} onClick={loadMore}>
          Pokaż więcej
        </button>
      )}
    </main>
  )
}