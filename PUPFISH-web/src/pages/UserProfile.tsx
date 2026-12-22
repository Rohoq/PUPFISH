import { useEffect, useState } from 'react'
import { Link, useParams } from 'react-router-dom'
import { fetchUserLibrary, fetchUserProfile, thumb, type LibraryEntry, type Profile } from '../api'

export default function UserProfile() {
  const { id } = useParams()
  const [profile, setProfile] = useState<Profile | null>(null)
  const [games, setGames] = useState<LibraryEntry[]>([])
  const [error, setError] = useState('')
  const [loading, setLoading] = useState(true)

  useEffect(() => {
    let cancelled = false
    const userId = Number(id)
    if (!Number.isInteger(userId) || userId < 1) {
      setError('Nie znaleziono użytkownika.')
      setLoading(false)
      return
    }

    Promise.all([fetchUserProfile(userId), fetchUserLibrary(userId)])
      .then(([user, library]) => {
        if (cancelled) return
        setProfile(user)
        setGames(library)
      })
      .catch((err: unknown) => {
        if (!cancelled) setError((err as Error).message)
      })
      .finally(() => {
        if (!cancelled) setLoading(false)
      })

    return () => { cancelled = true }
  }, [id])

  if (loading) {
    return <main className="container"><p className="muted">Ładowanie profilu…</p></main>
  }

  if (error || !profile) {
    return (
      <main className="container">
        <Link to="/dyskusje" className="back-home">← Wróć do dyskusji</Link>
        <p className="error">{error || 'Nie znaleziono użytkownika.'}</p>
      </main>
    )
  }

  return (
    <main className="container">
      <Link to="/dyskusje" className="back-home">← Wróć do dyskusji</Link>
      <p className="eyebrow">Profil gracza</p>
      <h1>{profile.username}</h1>

      <div className="profile-stats user-profile-stats">
        <div className="profile-stat"><strong className="profile-stat-count">{profile.library_count}</strong><span className="profile-stat-label">Gry w bibliotece</span></div>
        <div className="profile-stat"><strong className="profile-stat-count">{profile.friends_count}</strong><span className="profile-stat-label">Znajomi</span></div>
      </div>

      <h2 className="profile-section-title">Biblioteka gier</h2>
      {games.length === 0 ? (
        <p className="muted">Ten gracz nie dodał jeszcze gier do biblioteki.</p>
      ) : (
        <div className="user-library-grid">
          {games.map((entry) => (
            <Link key={entry.id} to={`/gry/${entry.game}`} className="user-library-card">
              <img src={thumb(entry.game, entry.game_cover_url)} alt="" />
              <strong>{entry.game_name}</strong>
              <span className="muted">{entry.state === 'playing' ? 'Gram' : entry.state === 'completed' ? 'Ukończona' : 'Porzucona'}</span>
            </Link>
          ))}
        </div>
      )}
    </main>
  )
}
