import { useEffect, useState } from 'react'
import { Link, useParams } from 'react-router-dom'
import AchievementBadge from '../components/AchievementBadge'
import {
  fetchPosts,
  fetchUserAchievements,
  fetchUserLibrary,
  fetchUserProfile,
  thumb,
  type Achievement,
  type ForumPost,
  type LibraryEntry,
  type Profile,
} from '../api'
import { fmtDate } from '../utils'

export default function UserProfile() {
  const { id } = useParams()
  const [profile, setProfile] = useState<Profile | null>(null)
  const [games, setGames] = useState<LibraryEntry[]>([])
  const [posts, setPosts] = useState<ForumPost[]>([])
  const [achievements, setAchievements] = useState<Achievement[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState('')

  useEffect(() => {
    let cancelled = false
    const userId = Number(id)
    if (!Number.isInteger(userId) || userId < 1) {
      setError('Nie znaleziono użytkownika.')
      setLoading(false)
      return
    }

    Promise.allSettled([
      fetchUserProfile(userId),
      fetchUserLibrary(userId),
      fetchPosts(),
      fetchUserAchievements(userId),
    ]).then(([userResult, gamesResult, postsResult, achievementsResult]) => {
      if (cancelled) return
      if (userResult.status === 'fulfilled') setProfile(userResult.value)
      else setError((userResult.reason as Error).message)
      if (gamesResult.status === 'fulfilled') setGames(gamesResult.value)
      if (postsResult.status === 'fulfilled') {
        setPosts(postsResult.value.filter((post) => post.user === userId))
      }
      if (achievementsResult.status === 'fulfilled') {
        setAchievements(achievementsResult.value.achievements)
      }
      setLoading(false)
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

  const favorites = games.filter((game) => game.is_favorite)
  const completed = games.filter((game) => game.state === 'completed').length
  const stats = [
    { icon: '🎮', label: 'Gry w bibliotece', count: profile.library_count },
    { icon: '✓', label: 'Ukończone gry', count: completed },
    { icon: '💬', label: 'Posty na forum', count: posts.length },
    { icon: '👥', label: 'Znajomi', count: profile.friends_count },
  ]

  return (
    <main className="container">
      <Link to="/dyskusje" className="back-home">← Wróć do dyskusji</Link>
      <p className="eyebrow">Profil gracza</p>
      <h1>{profile.username}</h1>

      <section className="profile-card">
        <div className="avatar" aria-hidden="true">👤</div>
        <div className="profile-info">
          <p className="muted" style={{ margin: '4px 0 0' }}>
            {profile.library_count} gier · {profile.friends_count} znajomych
          </p>
        </div>
      </section>

      <h2 className="profile-section-title">Statystyki gracza</h2>
      <div className="profile-stats">
        {stats.map((stat) => (
          <div key={stat.label} className="profile-stat">
            <span className="profile-stat-icon">{stat.icon}</span>
            <strong className="profile-stat-count">{stat.count}</strong>
            <span className="profile-stat-label">{stat.label}</span>
          </div>
        ))}
      </div>

      <div className="profile-section-head"><h2>Ulubione gry</h2></div>
      {favorites.length === 0 ? (
        <p className="muted">Brak ulubionych gier.</p>
      ) : (
        <div className="favorites-grid">
          {favorites.map((game) => (
            <Link key={game.id} to={`/gry/${game.game}`} className="favorite-card favorite-card-link">
              <img src={thumb(game.game, game.game_cover_url)} alt={game.game_name} loading="lazy" />
              <strong>{game.game_name}</strong>
              <span className="favorite-label">♡ Ulubiona</span>
            </Link>
          ))}
        </div>
      )}

      <div className="profile-section-head"><h2>Odznaki</h2></div>
      {achievements.length === 0 ? (
        <p className="muted">Brak odznak do wyświetlenia.</p>
      ) : (
        <section className="profile-badges user-profile-badges">
          <div className="profile-badges-scroll">
            {achievements.map((achievement) => (
              <div key={achievement.key} className={`profile-badge-item ${achievement.unlocked ? 'unlocked' : 'locked'}`}>
                <AchievementBadge achievement={achievement} />
                <span>{achievement.title}</span>
              </div>
            ))}
          </div>
        </section>
      )}

      <div className="profile-section-head">
        <h2>Dyskusje</h2>
        <Link to="/dyskusje" className="back-home">Wszystkie dyskusje →</Link>
      </div>
      {posts.length === 0 ? (
        <p className="muted">Ten gracz nie opublikował jeszcze żadnych postów.</p>
      ) : (
        <div className="user-profile-posts">
          {posts.map((post) => (
            <Link key={post.id} to={`/dyskusje/${post.id}`} className="post-card">
              <div className="post-meta">
                <span className="post-user">{post.game_name}</span>
                <span className="muted">{fmtDate(post.created_at)}</span>
              </div>
              <h2>{post.title}</h2>
              <p className="post-excerpt">{post.content}</p>
              <span className="post-link">{post.comments_count} komentarzy · Otwórz dyskusję →</span>
            </Link>
          ))}
        </div>
      )}

      <div className="profile-section-head"><h2>Biblioteka gier</h2></div>
      {games.length === 0 ? (
        <p className="muted">Ten gracz nie dodał jeszcze gier do biblioteki.</p>
      ) : (
        <div className="user-library-grid">
          {games.map((entry) => (
            <Link key={entry.id} to={`/gry/${entry.game}`} className="user-library-card">
              <img src={thumb(entry.game, entry.game_cover_url)} alt="" loading="lazy" />
              <strong>{entry.game_name}</strong>
              <span className="muted">{entry.state === 'playing' ? 'Gram' : entry.state === 'completed' ? 'Ukończona' : 'Porzucona'}</span>
            </Link>
          ))}
        </div>
      )}
    </main>
  )
}
