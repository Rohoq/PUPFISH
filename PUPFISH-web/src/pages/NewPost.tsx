import { useEffect, useState, type FormEvent } from 'react'
import { Link, useNavigate } from 'react-router-dom'
import { createPost, fetchGames, isLoggedIn, type Game } from '../api'

export default function NewPost() {
  const [q, setQ] = useState('')
  const [results, setResults] = useState<Game[]>([])
  const [game, setGame] = useState<Game | null>(null)
  const [title, setTitle] = useState('')
  const [content, setContent] = useState('')
  const [error, setError] = useState('')
  const [busy, setBusy] = useState(false)
  const navigate = useNavigate()

  useEffect(() => {
    if (!isLoggedIn()) navigate('/login')
  }, [navigate])

  useEffect(() => {
    const term = q.trim()
    if (term.length < 2) return
    const t = setTimeout(
      () => fetchGames(term).then((p) => setResults(p.results)).catch((e) => setError(e.message)),
      300,
    )
    return () => clearTimeout(t)
  }, [q])

  const visibleResults = q.trim().length < 2 || game ? [] : results

  async function submit(e: FormEvent) {
    e.preventDefault()
    if (!game) {
      setError('Wybierz grę, której dotyczy post')
      return
    }
    setBusy(true)
    setError('')
    try {
      const post = await createPost({ title: title.trim(), content: content.trim(), game: game.id })
      navigate(`/dyskusje/${post.id}`)
    } catch (err) {
      const msg = (err as Error).message
      if (msg === 'UNAUTHORIZED') navigate('/login')
      else setError(msg)
      setBusy(false)
    }
  }

  return (
    <main className="container">
      <Link to="/dyskusje" className="back">← Nowy post</Link>

      <form className="post-form" onSubmit={submit}>
        {game ? (
          <div className="row">
            <strong>{game.name}</strong>
            <button type="button" className="btn-small" onClick={() => { setGame(null); setQ('') }}>
              Zmień grę
            </button>
          </div>
        ) : (
          <input
            className="field"
            placeholder="Szukaj gry…"
            value={q}
            onChange={(e) => setQ(e.target.value)}
          />
        )}

        {visibleResults.length > 0 && (
          <div className="list">
            {visibleResults.slice(0, 6).map((g) => (
              <div key={g.id} className="row">
                <strong>{g.name}</strong>
                <button type="button" className="btn-small" onClick={() => setGame(g)}>Wybierz</button>
              </div>
            ))}
          </div>
        )}

        <input
          className="field"
          placeholder="Tytuł"
          maxLength={255}
          value={title}
          onChange={(e) => setTitle(e.target.value)}
          required
        />
        <textarea
          className="field"
          rows={7}
          placeholder="Co masz na myśli?"
          value={content}
          onChange={(e) => setContent(e.target.value)}
          required
        />

        {error && <p className="error">{error}</p>}
        <button className="btn-small" disabled={busy}>Opublikuj</button>
      </form>
    </main>
  )
}