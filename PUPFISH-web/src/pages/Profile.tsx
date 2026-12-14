import { useEffect, useState } from 'react'
import { Link, useNavigate } from 'react-router-dom'
import { useRef } from 'react'
import { fetchAchievements, type Achievement } from '../api'
import AchievementBadge from '../components/AchievementBadge'
import {
  fetchLibrary, fetchMe, fetchPosts, renameMe, logout,
  thumb, updateLibraryFavorite,
  type LibraryEntry, type Profile as ProfileData,
  type ForumPost,
} from '../api'

export default function Profile() {
  const [me, setMe] = useState<ProfileData | null>(null)
  const [items, setItems] = useState<LibraryEntry[]>([])
  const [posts, setPosts] = useState<ForumPost[] | null>(null)
  const [loading, setLoading] = useState(true)
  const [editing, setEditing] = useState(false)
  const [name, setName] = useState('')
  const [error, setError] = useState('')
  const [showFavorites, setShowFavorites] = useState(false)
  const [favoriteSearch, setFavoriteSearch] = useState('')
  const [savingFavorite, setSavingFavorite] = useState(false)
  const navigate = useNavigate()
  const [achievements, setAchievements] = useState<Achievement[]>([])
  const [achievementsLoading, setAchievementsLoading] = useState(true)
  const [achievementsError, setAchievementsError] = useState('')
  const badgesRef = useRef<HTMLDivElement>(null)

  useEffect(() => {
    Promise.allSettled([
      fetchMe(),
      fetchLibrary(),
      fetchPosts(),
    ]).then(([m, l, p]) => {
      const unauthorized = [m, l, p].some(
        (r) => r.status === 'rejected' &&
          (r.reason as Error).message === 'UNAUTHORIZED',
      )

      if (unauthorized) return navigate('/login')

      if (m.status === 'fulfilled') setMe(m.value)
      if (l.status === 'fulfilled') setItems(l.value)
      if (p.status === 'fulfilled') setPosts(p.value)

      if ([m, l, p].some((r) => r.status === 'rejected')) {
        setError('Nie udało się pobrać wszystkich danych profilu.')
      }

      setLoading(false)
    })
  }, [navigate])

  useEffect(() => {
    fetchAchievements()
      .then((data) => setAchievements(data.achievements))
      .catch((e: Error) => {
        if (e.message === 'UNAUTHORIZED') {
          navigate('/login')
        } else {
          setAchievementsError(e.message)
        }
      })
      .finally(() => setAchievementsLoading(false))
  }, [navigate])

  async function saveName() {
    try {
      const updated = await renameMe(name.trim())
      setMe(updated)

      // Aktualizacja postów po zmianie nazwy użytkownika
      setPosts((prev) => prev?.map((p) =>
        p.username === me?.username
          ? { ...p, username: updated.username }
          : p
      ) ?? null)

      setEditing(false)
      setError('')
    } catch (e) {
      setError((e as Error).message)
    }
  }

  function onLogout() {
    logout()
    navigate('/')
  }

  const favorites = items.filter((i) => i.is_favorite)

const availableGames = items.filter(
  (i) =>
    !i.is_favorite &&
    i.game_name.toLowerCase().includes(favoriteSearch.toLowerCase())
)

async function toggleFavorite(item: LibraryEntry) {
  if (savingFavorite) return

  if (!item.is_favorite && favorites.length >= 3) {
    setError('Możesz mieć maksymalnie 3 ulubione gry.')
    return
  }

  setSavingFavorite(true)
  setError('')

  try {
    const updated = await updateLibraryFavorite(
      item.id,
      !item.is_favorite
    )

    setItems((prev) =>
      prev.map((i) => i.id === updated.id ? updated : i)
    )

    fetchAchievements()
      .then((data) => {
        setAchievements(data.achievements)
        setAchievementsError('')
      })
      .catch((e: Error) => setAchievementsError(e.message))

    setShowFavorites(false)
    setFavoriteSearch('')
  } catch (e) {
    if ((e as Error).message === 'UNAUTHORIZED') {
      navigate('/login')
      return
    }

    setError((e as Error).message)
  } finally {
    setSavingFavorite(false)
  }
}

  // Statystyki gracza
  const completed = items.filter(
    (i) => i.state === 'completed'
  ).length

  const postsCount = posts !== null && me
    ? posts.filter((p) => p.username === me.username).length
    : '—'

  const stats = [
    {
      icon: '🎮',
      label: 'Gry w bibliotece',
      count: me?.library_count ?? items.length,
    },
    {
      icon: '✓',
      label: 'Ukończone gry',
      count: completed,
    },
    {
      icon: '💬',
      label: 'Posty na forum',
      count: postsCount,
    },
    {
      icon: '👥',
      label: 'Znajomi',
      count: me?.friends_count ?? '—',
    },
  ]

  function scrollBadges(direction: number) {
    badgesRef.current?.scrollBy({
      left: direction * 340,
      behavior: 'smooth',
    })
  }

  return (
    <main className="container">
      <p className="eyebrow">Twoje miejsce w ławicy</p>
      <h1>Mój profil</h1>

      {/* Kafelek profilu */}
      <section className="profile-card">
        <div className="avatar">👤</div>

        <div className="profile-info">
          {editing ? (
            <div className="profile-edit">
              <input
                className="search"
                style={{ margin: 0 }}
                value={name}
                onChange={(e) => setName(e.target.value)}
              />

              <button
                className="btn-small"
                onClick={saveName}
                disabled={!name.trim()}
              >
                Zapisz
              </button>

              <button
                className="btn-small danger"
                onClick={() => setEditing(false)}
              >
                Anuluj
              </button>
            </div>
          ) : (
            <h2>{me?.username ?? '—'}</h2>
          )}

          <p className="muted" style={{ margin: '4px 0 0' }}>
            {me?.library_count ?? items.length} gier ·{' '}
            {me?.friends_count ?? 0} znajomych
          </p>
        </div>

        <div className="profile-actions">
          {!editing && (
            <button
              className="btn-small"
              onClick={() => {
                setName(me?.username ?? '')
                setEditing(true)
              }}
            >
              Zmień nazwę
            </button>
          )}

          <Link to="/znajomi" className="btn-small">
            Znajomi
          </Link>

          <button
            className="btn-small danger"
            onClick={onLogout}
          >
            Wyloguj
          </button>
        </div>
      </section>

      {error && <p className="error">{error}</p>}
      {loading && <p className="muted">Ładowanie…</p>}

      {/* Statystyki gracza */}
      <h2 className="profile-section-title">
        Statystyki gracza
      </h2>

      <div className="profile-stats">
        {stats.map((s) => (
          <div key={s.label} className="profile-stat">
            <span className="profile-stat-icon">
              {s.icon}
            </span>

            <strong className="profile-stat-count">
              {loading ? '—' : s.count}
            </strong>

            <span className="profile-stat-label">
              {s.label}
            </span>
          </div>
        ))}
      </div>

      {/* Ulubione gry */}
      <div className="profile-section-head">
        <h2>Ulubione gry</h2>

        <Link to="/biblioteka" className="back-home">
          Przejdź do biblioteki →
        </Link>
      </div>

      <div className="favorites-grid">
        {favorites.map((i) => (
          <div key={i.id} className="favorite-card">
            <img
              src={thumb(i.game, i.game_cover_url)}
              alt={i.game_name}
              loading="lazy"
            />

            <strong>{i.game_name}</strong>

            <div className="favorite-card-footer">
              <span className="favorite-label">♥ Ulubiona</span>

              <button
                className="favorite-remove"
                onClick={() => toggleFavorite(i)}
                disabled={savingFavorite}
                title="Usuń z ulubionych"
                aria-label={`Usuń ${i.game_name} z ulubionych`}
              >
                ×
              </button>
            </div>
          </div>
        ))}

        {Array.from(
          { length: Math.max(0, 3 - favorites.length) },
          (_, n) => (
            <button
              key={n}
              className="favorite-empty"
              disabled={loading || savingFavorite}
              onClick={() => {
                setFavoriteSearch('')
                setShowFavorites(true)
              }}
            >
              <span className="favorite-plus">+</span>
              <span>Dodaj ulubioną grę</span>
            </button>
          )
        )}
      </div>

      {/* Okno wyboru ulubionej gry */}
      {showFavorites && (
        <div
          className="favorite-overlay"
          onClick={() => setShowFavorites(false)}
        >
          <section
            className="favorite-modal"
            role="dialog"
            aria-modal="true"
            aria-labelledby="favorite-modal-title"
            onClick={(e) => e.stopPropagation()}
          >
            <div className="favorite-modal-head">
              <h2 id="favorite-modal-title">
                Wybierz ulubioną grę
              </h2>

              <button
                className="favorite-remove"
                onClick={() => setShowFavorites(false)}
                aria-label="Zamknij"
              >
                ×
              </button>
            </div>

            <p className="muted">
              Wybierz grę ze swojej biblioteki.
            </p>

            <input
              className="search"
              placeholder="Szukaj gry..."
              aria-label="Szukaj gry"
              value={favoriteSearch}
              onChange={(e) => setFavoriteSearch(e.target.value)}
              autoFocus
            />

            {error && <p className="error">{error}</p>}

            <div className="favorite-picker-list">
              {availableGames.length === 0 && (
                <p className="muted">
                  Brak gier do wyświetlenia.
                </p>
              )}

              {availableGames.map((i) => (
                <div key={i.id} className="favorite-picker-row">
                  <img
                    src={thumb(i.game, i.game_cover_url)}
                    alt={i.game_name}
                  />

                  <strong>{i.game_name}</strong>

                  <button
                    className="btn-small"
                    disabled={savingFavorite}
                    onClick={() => toggleFavorite(i)}
                  >
                    Dodaj
                  </button>
                </div>
              ))}
            </div>
          </section>
        </div>
      )}
      
      {/* Moje odznaki */}
      <div className="profile-section-head">
        <h2>Moje odznaki</h2>

        <Link to="/osiagniecia" className="back-home">
          Wszystkie osiągnięcia →
        </Link>
      </div>

      {achievementsLoading && (
        <p className="muted">Ładowanie odznak…</p>
      )}

      {achievementsError && (
        <p className="error">{achievementsError}</p>
      )}

      {achievements.length > 0 && (
        <section className="profile-badges">
          <button
            className="badges-arrow"
            onClick={() => scrollBadges(-1)}
            aria-label="Przewiń odznaki w lewo"
          >
            ‹
          </button>

          <div className="profile-badges-scroll" ref={badgesRef}>
            {achievements.map((a) => (
              <div
                key={a.key}
                className={`profile-badge-item ${
                  a.unlocked ? 'unlocked' : 'locked'
                }`}
              >
                <AchievementBadge achievement={a} />

                <span>{a.title}</span>
              </div>
            ))}
          </div>

          <button
            className="badges-arrow"
            onClick={() => scrollBadges(1)}
            aria-label="Przewiń odznaki w prawo"
          >
            ›
          </button>
        </section>
      )}
    </main>
  )
}