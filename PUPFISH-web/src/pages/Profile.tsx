import { useEffect, useState } from 'react'
import { Link, useNavigate } from 'react-router-dom'
import {
  fetchLibrary, fetchMe, renameMe, logout, thumb, STATE_LABELS,
  type LibraryEntry, type Profile as ProfileData,
} from '../api'

export default function Profile() {
  const [me, setMe] = useState<ProfileData | null>(null)
  const [items, setItems] = useState<LibraryEntry[]>([])
  const [loading, setLoading] = useState(true)
  const [editing, setEditing] = useState(false)
  const [name, setName] = useState('')
  const [error, setError] = useState('')
  const navigate = useNavigate()

  useEffect(() => {
    Promise.allSettled([fetchMe(), fetchLibrary()]).then(([m, l]) => {
      const unauthorized = [m, l].some(
        (r) => r.status === 'rejected' && (r.reason as Error).message === 'UNAUTHORIZED',
      )
      if (unauthorized) return navigate('/login')
      if (m.status === 'fulfilled') setMe(m.value)
      if (l.status === 'fulfilled') setItems(l.value)
      setLoading(false)
    })
  }, [navigate])

  async function saveName() {
    try {
      const updated = await renameMe(name.trim())
      setMe(updated)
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

  return (
    <main className="container">
      <p className="eyebrow">Twoje miejsce w ławicy</p>
      <h1>Mój profil</h1>

      <section className="profile-card">
        <div className="avatar">👤</div>
        <div>
          {editing ? (
            <div style={{ display: 'flex', gap: 8 }}>
              <input className="search" style={{ margin: 0 }} value={name} onChange={(e) => setName(e.target.value)} />
              <button className="btn-small" onClick={saveName}>Zapisz</button>
              <button className="btn-small danger" onClick={() => setEditing(false)}>Anuluj</button>
            </div>
          ) : (
            <h2 style={{ margin: 0 }}>{me?.username ?? '—'}</h2>
          )}
          <p className="muted" style={{ margin: '4px 0 0' }}>
            {me?.library_count ?? items.length} gier · {me?.friends_count ?? 0} znajomych
          </p>
          {error && <p className="error">{error}</p>}
        </div>
        <div className="profile-actions">
          {!editing && (
            <button className="btn-small" onClick={() => { setName(me?.username ?? ''); setEditing(true) }}>
              Zmień nazwę
            </button>
          )}
          <Link to="/znajomi" className="btn-small" style={{ marginTop: 6 }}>Znajomi</Link>
          <button className="btn-small danger" onClick={onLogout}>Wyloguj</button>
        </div>
      </section>

      <h2>Moja biblioteka</h2>
      <p className="muted">{items.length} gier · statusy i oceny gracza</p>
      {loading && <p className="muted">Ładowanie…</p>}

      <div className="list">
        {items.map((i) => (
          <Link key={i.id} to="/biblioteka" className="row profile-game">
            <img src={thumb(i.game, i.game_cover_url)} alt={i.game_name} loading="lazy" />
            <div style={{ flex: 1 }}>
              <strong>{i.game_name}</strong>
              <div>
                <span className="tag">{STATE_LABELS[i.state]}</span>{' '}
                <span className="muted">{i.rating != null ? `★ ${i.rating}/10` : 'brak oceny'}</span>
              </div>
            </div>
            <span>›</span>
          </Link>
        ))}
      </div>
    </main>
  )
}