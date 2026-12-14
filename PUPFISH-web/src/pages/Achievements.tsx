import { useEffect, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import {
  fetchAchievements,
  type AchievementsData,
} from '../api'
import AchievementBadge from '../components/AchievementBadge'

type Filter = 'all' | 'locked' | 'unlocked'

const categories = [
  { key: 'library', label: 'Biblioteka gier' },
  { key: 'ratings', label: 'Oceny gier' },
  { key: 'forum', label: 'Forum' },
  { key: 'social', label: 'Znajomi i profil' },
]

const filters: { key: Filter; label: string }[] = [
  { key: 'all', label: 'Wszystkie' },
  { key: 'locked', label: 'W trakcie' },
  { key: 'unlocked', label: 'Zdobyte' },
]

export default function Achievements() {
  const [data, setData] = useState<AchievementsData | null>(null)
  const [filter, setFilter] = useState<Filter>('all')
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState('')
  const navigate = useNavigate()

  useEffect(() => {
    fetchAchievements()
      .then(setData)
      .catch((e: Error) => {
        if (e.message === 'UNAUTHORIZED') {
          navigate('/login')
        } else {
          setError(e.message)
        }
      })
      .finally(() => setLoading(false))
  }, [navigate])

  const total = data?.total ?? 0
  const unlocked = data?.unlocked_count ?? 0

  const percentage = total > 0
    ? Math.round((unlocked / total) * 100)
    : 0

  const visibleAchievements = (data?.achievements ?? []).filter((a) => {
    if (filter === 'unlocked') return a.unlocked
    if (filter === 'locked') return !a.unlocked
    return true
  })

  return (
    <main className="container">
      <p className="eyebrow">Rozwijaj swoje konto</p>
      <h1>Osiągnięcia</h1>

      <p className="muted">
        Wykonuj zadania i zdobywaj wyjątkowe odznaki.
      </p>

      {loading && <p className="muted">Ładowanie…</p>}
      {error && <p className="error">{error}</p>}

      {data && (
        <>
          {/* Ogólny postęp */}
          <section className="achievements-summary">
            <div className="achievements-summary-head">
              <div className="achievements-summary-icon">
                🏆
              </div>

              <div className="achievements-summary-info">
                <h2>Twoje osiągnięcia</h2>
                <p className="muted">
                  Zdobyto {unlocked} z {total} odznak
                </p>
              </div>

              <strong className="achievements-percentage">
                {percentage}%
              </strong>
            </div>

            <div className="achievement-progress-track">
              <div
                className="achievement-progress-fill"
                style={{ width: `${percentage}%` }}
              />
            </div>
          </section>

          {/* Filtry */}
          <div className="chips">
            {filters.map((f) => (
              <button
                key={f.key}
                className={`chip ${filter === f.key ? 'active' : ''}`}
                onClick={() => setFilter(f.key)}
              >
                {f.label}
              </button>
            ))}
          </div>

          {/* Lista osiągnięć */}
          {categories.map((category) => {
            const achievements = visibleAchievements.filter(
              (a) => a.category === category.key
            )

            if (achievements.length === 0) return null

            return (
              <section
                key={category.key}
                className="achievement-category"
              >
                <h2>{category.label}</h2>

                <div className="achievement-list">
                  {achievements.map((a) => {
                    const progress = Math.min(
                      100,
                      (a.progress / a.target) * 100
                    )

                    return (
                      <article
                        key={a.key}
                        className={`achievement-card ${
                          a.unlocked ? 'unlocked' : 'locked'
                        }`}
                      >
                        <div className="achievement-content">
                          <div className="achievement-title">
                            <strong>{a.title}</strong>

                            {a.unlocked && (
                              <span className="achievement-check">
                                ✓
                              </span>
                            )}
                          </div>

                          <p className="achievement-description">
                            {a.description}
                          </p>

                          <div className="achievement-progress-row">
                            <div className="achievement-progress-track">
                              <div
                                className="achievement-progress-fill"
                                style={{ width: `${progress}%` }}
                              />
                            </div>

                            <span className="achievement-progress-value">
                              {a.progress}/{a.target}
                            </span>
                          </div>
                        </div>

                        <AchievementBadge achievement={a} />
                      </article>
                    )
                  })}
                </div>
              </section>
            )
          })}

          {visibleAchievements.length === 0 && (
            <div className="achievements-empty">
              <p className="muted">
                Brak osiągnięć w tej kategorii.
              </p>
            </div>
          )}
        </>
      )}
    </main>
  )
}