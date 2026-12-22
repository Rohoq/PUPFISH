import { useEffect, useState } from 'react'
import { Link } from 'react-router-dom'
import { fetchRecommendations, isLoggedIn, logout, thumb, type Recommendation } from '../api'

export default function Home() {
  const logged = isLoggedIn()
  const [recs, setRecs] = useState<Recommendation[]>([])
  const [loading, setLoading] = useState(logged)
  const [error, setError] = useState('')

  useEffect(() => {
    if (!logged) return
    fetchRecommendations()
      .then(setRecs)
      .catch((e) => {
        if (e.message !== 'UNAUTHORIZED') setError(e.message)
      })
      .finally(() => setLoading(false))
  }, [logged])

  const hero = recs[0]

  return (
    <main className="container">
      <p className="muted">Cześć! Dobrze Cię widzieć.</p>
      <h1 className="home-title">Dobrze trafiłeś.</h1>
      <p className="muted">Małe odkrycia. Wielkie przygody. Twój świat gier.</p>

      <section
        className="banner hero"
        style={
          hero?.cover_url
            ? {
                backgroundImage: `linear-gradient(90deg, rgba(5,60,70,.92) 40%, rgba(5,60,70,.55)), url(${hero.cover_url})`,
              }
            : undefined
        }
      >
        <span className="hero-pill">Pora na nową przygodę</span>
        <h2>Daj się porwać nowej przygodzie.</h2>
        <p>
          {hero
            ? `Odkryj świat gry ${hero.name}.`
            : 'Znajdź coś dla siebie w katalogu gier.'}
        </p>
        <Link to={hero ? `/gry/${hero.id}` : '/odkrywaj'} className="btn">→ Poznaj grę</Link>
      </section>

      {logged ? (
        <>
          <h2>Dla Ciebie</h2>
          <p className="muted">Propozycje na podstawie Twojej biblioteki i ocen znajomych.</p>

          {error && <p className="error">{error}</p>}
          {loading && <p className="muted">Ładowanie…</p>}
          {!loading && recs.length === 0 && !error && (
            <p className="muted">
              Dodaj kilka gier do biblioteki, a podpowiemy, w co zagrać dalej.{' '}
              <Link to="/odkrywaj"><u>Przeglądaj katalog</u></Link>
            </p>
          )}

          <div className="rec-grid">
            {recs.slice(0, 6).map((r) => (
              <Link key={r.id} to={`/gry/${r.id}`} className="rec-card clickable-rec-card">
                <img src={thumb(r.id, r.cover_url)} alt={r.name} loading="lazy" />
                <div className="rec-body">
                  <strong>{r.name}</strong>
                  <p className="muted">{r.recommendation_reason}</p>
                  <div className="rec-rating">
                    <span className="muted">Krytycy IGDB</span>
                    {r.critic_rating != null ? (
                      <span className="rec-score">{r.critic_rating.toFixed(1)}/10</span>
                    ) : (
                      <span className="rec-score none">Brak ocen</span>
                    )}
                  </div>
                </div>
              </Link>
            ))}
          </div>
        </>
      ) : (
        <p className="muted">
          Zaloguj się, aby zobaczyć propozycje dopasowane do Twojej biblioteki.
        </p>
      )}

      <p className="muted" style={{ marginTop: 24 }}>
        {logged ? (
          <a href="/" onClick={() => logout()}><u>Wyloguj</u></a>
        ) : (
          <>
            <Link to="/login"><u>Zaloguj się</u></Link> lub{' '}
            <Link to="/register"><u>załóż konto</u></Link>
          </>
        )}
      </p>
    </main>
  )
}
