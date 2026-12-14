import { useEffect, useState } from 'react'
import { fetchGames, thumb, type Game } from '../api'

const TOP = 50

export default function Rankings() {
  const [games, setGames] = useState<Game[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState('')

  useEffect(() => {
    async function load() {
      const all: Game[] = []
      // pobieramy kolejne strony posortowane wg graczy, aż uzbieramy TOP gier z ocenami
      for (let page = 1; all.length < TOP; page++) {
        const d = await fetchGames('', page, 'players')
        all.push(...d.results.filter((g) => g.community_rating != null))
        if (!d.next) break
      }
      setGames(all.slice(0, TOP))
    }
    load()
      .catch((e) => setError(e.message))
      .finally(() => setLoading(false))
  }, [])

  return (
    <main className="container">
      <p className="eyebrow">Rankingi</p>
      <h1 className="rank-title">Top {TOP} gier użytkowników PUPFISH</h1>
      <p className="muted">Na podstawie ocen naszych graczy.</p>

      {error && <p className="error">{error}</p>}
      {loading && <p className="muted">Ładowanie…</p>}
      {!loading && !error && games.length === 0 && (
        <p className="muted">Nie ma jeszcze gier ocenionych przez graczy.</p>
      )}

      <ol className="rank-list">
        {games.map((g, i) => (
          <li key={g.id} className="rank-row">
            <span className={`rank-pos ${i < 3 ? 'top' : ''}`}>{i + 1}</span>
            <img src={thumb(g.id, g.cover_url)} alt={g.name} loading="lazy" />
            <div className="rank-info">
              <strong>{g.name}</strong>
              <span className="muted">
                Premiera: {g.release_date} · {g.community_rating_count} ocen
              </span>
            </div>
            <span className="rank-score">🐟 {g.community_rating!.toFixed(1)}/10</span>
          </li>
        ))}
      </ol>
    </main>
  )
}