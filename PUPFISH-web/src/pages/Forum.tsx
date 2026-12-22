import { useEffect, useState } from 'react'
import { Link } from 'react-router-dom'
import { fetchPosts, isLoggedIn, type ForumPost } from '../api'
import { fmtDate } from '../utils'

export default function Forum() {
  const [posts, setPosts] = useState<ForumPost[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState('')

  useEffect(() => {
    let cancelled = false

    fetchPosts()
      .then((items) => {
        if (!cancelled) setPosts(items)
      })
      .catch((err: unknown) => {
        if (!cancelled) setError((err as Error).message)
      })
      .finally(() => {
        if (!cancelled) setLoading(false)
      })

    return () => {
      cancelled = true
    }
  }, [])

  return (
    <main className="container">
      <header className="forum-head">
        <div>
          <p className="eyebrow">Społeczność Pupfish</p>
          <h1>Dyskusje</h1>
          <p className="muted">Rozmawiaj o grach z innymi graczami.</p>
        </div>
        {isLoggedIn() ? (
          <Link className="btn-small" to="/dyskusje/nowy">Utwórz dyskusję</Link>
        ) : (
          <Link className="btn-small" to="/login">Zaloguj się, aby dodać post</Link>
        )}
      </header>

      {loading && <p className="muted">Ładowanie dyskusji…</p>}
      {!loading && error && <p className="error">Nie udało się pobrać dyskusji: {error}</p>}
      {!loading && !error && posts.length === 0 && (
        <section className="post-comments-empty">
          <h2>Nie ma jeszcze dyskusji</h2>
          <p className="muted">Dodaj pierwszy post i rozpocznij rozmowę o grze.</p>
        </section>
      )}

      <div className="list">
        {posts.map((post) => (
          <Link key={post.id} to={`/dyskusje/${post.id}`} className="post-card">
            <div className="post-meta">
              <span className="post-user">{post.username}</span>
              <span className="muted">{fmtDate(post.created_at)}</span>
            </div>
            <h2>{post.title}</h2>
            <p className="muted">Gra: {post.game_name}</p>
            <p className="post-excerpt">{post.content}</p>
            <span className="post-link">{post.comments_count} komentarzy · Otwórz dyskusję →</span>
          </Link>
        ))}
      </div>
    </main>
  )
}
