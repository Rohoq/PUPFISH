import { useEffect, useState } from 'react'
import { fetchTopRated, thumb, type RankedGame } from '../api'
import { fmtRating100 } from '../utils'

export default function Rankings() {
  const [games, setGames] = useState<RankedGame[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState('')

  useEffect(() => {
    fetchTopRated()
      .then(setGames)
      .catch((e) => setError(e.message))
      .finally(() => setLoading(false))
  }, [])

  return (
    <main className="container">
      <p className="eyebrow">Rankingi</p>
      <h1 className="rank-title">Top 50 najlepiej ocenianych gier</h1>
      <p className="muted">Na podstawie ocen graczy z IGDB.</p>

      {error && <p className="error">{error}</p>}
      {loading && <p className="muted">Ładowanie…</p>}

      <ol className="rank-list">
        {games.map((g, i) => (
          <li key={g.id} className="rank-row">
            <span className={`rank-pos ${i < 3 ? 'top' : ''}`}>{i + 1}</span>
            <img src={thumb(g.id, g.cover_url)} alt={g.name} loading="lazy" />
            <div className="rank-info">
              <strong>{g.name}</strong>
              <span className="muted">
                Premiera: {g.release_date} · {g.rating_count} ocen
              </span>
            </div>
            <span className="rank-score">⭐ {fmtRating100(g.rating)}</span>
          </li>
        ))}
      </ol>
    </main>
  )
}