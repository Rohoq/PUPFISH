import { useEffect, useState } from 'react'
import { Link, useNavigate } from 'react-router-dom'
import {
  addToLibrary, fetchGames, fetchLibrary, isLoggedIn,
  thumb, type Game, type GameSort, type GameOrder,
} from '../api'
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
  const [libraryIds, setLibraryIds] = useState<Set<number>>(new Set())
  const [addingIds, setAddingIds] = useState<Set<number>>(new Set())
  const [libraryLoading, setLibraryLoading] = useState(isLoggedIn())
  const navigate = useNavigate()

  // Pobieranie gier znajdujących się w bibliotece
  useEffect(() => {
    if (!isLoggedIn()) return

    let cancelled = false

    fetchLibrary()
      .then((items) => {
        if (!cancelled) {
          setLibraryIds(new Set(items.map((i) => i.game)))
        }
      })
      .catch((e: Error) => {
        if (!cancelled && e.message !== 'UNAUTHORIZED') {
          setInfo(e.message)
        }
      })
      .finally(() => {
        if (!cancelled) setLibraryLoading(false)
      })

    return () => {
      cancelled = true
    }
  }, [])

  // Nowe wyszukiwanie lub zmiana sortowania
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
    if (!isLoggedIn()) {
      navigate('/login')
      return
    }

    if (libraryIds.has(g.id) || addingIds.has(g.id)) return

    setInfo('')
    setAddingIds((prev) => new Set([...prev, g.id]))

    try {
      await addToLibrary(g.id)
      setLibraryIds((prev) => new Set([...prev, g.id]))
    } catch (e) {
      const msg = (e as Error).message

      if (msg === 'UNAUTHORIZED') {
        navigate('/login')
      } else if (msg === 'ALREADY_IN_LIBRARY') {
        setLibraryIds((prev) => new Set([...prev, g.id]))
      } else {
        setInfo(msg)
      }
    } finally {
      setAddingIds((prev) => {
        const next = new Set(prev)
        next.delete(g.id)
        return next
      })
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
        {games.map((g) => {
          const inLibrary = libraryIds.has(g.id)
          const adding = addingIds.has(g.id)

          return (
            <article
              key={g.id}
              className="card clickable-game-card"
              tabIndex={0}
              role="link"
              aria-label={`Otwórz profil gry ${g.name}`}
              onClick={() => navigate(`/gry/${g.id}`)}
              onKeyDown={(e) => {
                if (e.target === e.currentTarget && e.key === 'Enter') {
                  navigate(`/gry/${g.id}`)
                }
              }}
            >
              <img
                src={thumb(g.id, g.cover_url)}
                alt={g.name}
                loading="lazy"
              />

              <strong>{g.name}</strong>

              <div className="muted">
                Premiera: {g.release_date}
              </div>

              <Rating g={g} sort={sort} />

              <div
                className="game-card-action"
                onClick={(e) => e.stopPropagation()}
              >
                <button
                  className={`btn-small ${inLibrary ? 'already-added' : ''}`}
                  disabled={inLibrary || adding || libraryLoading}
                  onClick={() => add(g)}
                >
                  {inLibrary
                    ? '✓ Już dodana'
                    : adding
                      ? 'Dodawanie…'
                      : '+ Do biblioteki'}
                </button>
              </div>
            </article>
          )
        })}
      </div>

      {hasMore && (
        <button
          className="btn-small"
          style={{ marginTop: 24 }}
          onClick={loadMore}
        >
          Pokaż więcej
        </button>
      )}
    </main>
  )
}