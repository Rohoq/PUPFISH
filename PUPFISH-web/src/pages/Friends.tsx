import { useCallback, useEffect, useState } from 'react'
import { Link, useNavigate } from 'react-router-dom'
import {
  acceptFriend, fetchFriends, removeFriend, searchUsers, sendFriendRequest,
  type Friendship, type UserSummary,
} from '../api'

type Tab = 'accepted' | 'incoming' | 'outgoing'
const TABS: { id: Tab; label: string }[] = [
  { id: 'accepted', label: 'Moi znajomi' },
  { id: 'incoming', label: 'Otrzymane' },
  { id: 'outgoing', label: 'Wysłane' },
]

export default function Friends() {
  const [tab, setTab] = useState<Tab>('accepted')
  const [list, setList] = useState<Friendship[]>([])
  const [q, setQ] = useState('')
  const [results, setResults] = useState<UserSummary[]>([])
  const [info, setInfo] = useState('')
  const navigate = useNavigate()

  const handle = useCallback((e: unknown) => {
    const msg = (e as Error).message
    if (msg === 'UNAUTHORIZED') navigate('/login')
    else setInfo(msg)
  }, [navigate])

  const load = useCallback(() => {
    const req =
      tab === 'accepted' ? fetchFriends('accepted')
      : tab === 'incoming' ? fetchFriends('pending', 'incoming')
      : fetchFriends('pending', 'outgoing')
    req.then(setList).catch(handle)
  }, [tab, handle])

  useEffect(load, [load])

  useEffect(() => {
    const term = q.trim()
    if (term.length < 2) return
    const t = setTimeout(() => searchUsers(term).then(setResults).catch(handle), 300)
    return () => clearTimeout(t)
  }, [q, handle])
  
  const visibleResults = q.trim().length < 2 ? [] : results

  async function run(action: () => Promise<void>, okMsg: string) {
    try {
      await action()
      setInfo(okMsg)
      load()
    } catch (e) {
      handle(e)
    }
  }

  return (
    <main className="container">
      <Link to="/profil" className="back">← Znajomi</Link>
      <p className="muted">Dobre gry są jeszcze lepsze w dobrym towarzystwie.</p>

      <input
        className="search"
        placeholder="Szukaj graczy po nazwie…"
        value={q}
        onChange={(e) => setQ(e.target.value)}
      />
      <p className="muted" style={{ marginTop: -16 }}>Wpisz co najmniej 2 znaki.</p>

      {visibleResults.length > 0 && (
        <div className="list" style={{ marginBottom: 24 }}>
          {results.map((u) => (
            <div key={u.id} className="row">
              <strong>{u.username}</strong>
              <button
                className="btn-small"
                onClick={() => run(() => sendFriendRequest(u.id), `Wysłano zaproszenie do ${u.username}`)}
              >
                Dodaj do znajomych
              </button>
            </div>
          ))}
        </div>
      )}

      <div className="chips">
        {TABS.map((t) => (
          <button key={t.id} className={`chip ${tab === t.id ? 'active' : ''}`} onClick={() => { setTab(t.id); setInfo('') }}>
            {t.label}
          </button>
        ))}
      </div>

      {info && <p className="muted">{info}</p>}
      {list.length === 0 && <p className="muted">Brak pozycji na tej liście.</p>}

      <div className="list">
        {list.map((f) => (
          <div key={f.user.id} className="row">
            <strong>{f.user.username}</strong>
            <div style={{ display: 'flex', gap: 8 }}>
              {tab === 'incoming' && (
                <button className="btn-small" onClick={() => run(() => acceptFriend(f.user.id), 'Zaakceptowano')}>
                  Akceptuj
                </button>
              )}
              <button
                className="btn-small danger"
                onClick={() => run(() => removeFriend(f.user.id), tab === 'accepted' ? 'Usunięto ze znajomych' : 'Zaproszenie usunięte')}
              >
                {tab === 'accepted' ? 'Usuń ze znajomych' : tab === 'incoming' ? 'Odrzuć' : 'Cofnij'}
              </button>
            </div>
          </div>
        ))}
      </div>
    </main>
  )
}