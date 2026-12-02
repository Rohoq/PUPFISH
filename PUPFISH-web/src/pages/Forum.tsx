import { useEffect, useState } from 'react'
import { Link, useNavigate } from 'react-router-dom'
import { fetchPosts, type ForumPost } from '../api'
import { fmtDate } from '../utils'

export default function Forum() {
  const [posts, setPosts] = useState<ForumPost[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState('')
  const navigate = useNavigate()

  useEffect(() => {
    fetchPosts()
      .then(setPosts)
      .catch((e) => {
        if (e.message === 'UNAUTHORIZED') navigate('/login')
        else setError(e.message)
      })
      .finally(() => setLoading(false))
  }, [navigate])

  return (
    <main className="container">
        <div className="forum-head">
        <div>
            <h1>Dyskusje</h1>
            <p className="eyebrow">Najlepiej gra się razem</p>
            <p className="muted">Wymieniaj się historiami, pytaj i poznawaj swoją ławicę.</p>
        </div>
        <Link to="/dyskusje/nowy" className="btn-small">＋ Nowy post</Link>
        </div>

      {error && <p className="error">{error}</p>}
      {loading && <p className="muted">Ładowanie…</p>}
      {!loading && posts.length === 0 && !error && (
        <p className="muted">Nikt jeszcze nic nie napisał. Zacznij pierwszy!</p>
      )}

      <div className="list">
        {posts.map((p) => (
          <Link key={p.id} to={`/dyskusje/${p.id}`} className="post-card">
            <div className="post-meta">
              <span className="post-user">{p.username}</span>
              <span className="muted">{fmtDate(p.created_at)}</span>
            </div>
            <h2>{p.game_name} — {p.title}</h2>
            <p className="post-excerpt">{p.content}</p>
            <span className="post-link">
              Zobacz dyskusję i komentarze ({p.comments_count}) ›
            </span>
          </Link>
        ))}
      </div>
    </main>
  )
}