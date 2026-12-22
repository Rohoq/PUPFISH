import { useCallback, useEffect, useState, type FormEvent } from 'react'
import { Link, useNavigate, useParams } from 'react-router-dom'
import {
  addComment,
  deleteComment,
  deletePost,
  fetchComments,
  fetchPost,
  fetchGame,
  isLoggedIn,
  thumb,
  type Game,
  type ForumPost,
  type PostComment,
} from '../api'
import { fmtDate } from '../utils'

function UserIcon() {
  return (
    <div className="game-post-avatar">
      <svg
        width="19"
        height="19"
        viewBox="0 0 24 24"
        fill="none"
        stroke="currentColor"
        strokeWidth="1.8"
        strokeLinecap="round"
        strokeLinejoin="round"
        aria-hidden="true"
      >
        <circle cx="12" cy="8" r="4" />
        <path d="M4 21v-2a8 8 0 0 1 16 0v2" />
      </svg>
    </div>
  )
}

export default function PostDetail() {
  const postId = Number(useParams().id)

  const [post, setPost] = useState<ForumPost | null>(null)
  const [game, setGame] = useState<Game | null>(null)
  const [comments, setComments] = useState<PostComment[]>([])
  const [text, setText] = useState('')
  const [error, setError] = useState('')
  const [busy, setBusy] = useState(false)

  const navigate = useNavigate()

  const handle = useCallback((e: unknown) => {
    const msg = (e as Error).message

    if (msg === 'UNAUTHORIZED') navigate('/login')
    else setError(msg)
  }, [navigate])

  const load = useCallback(() => {
    fetchPost(postId).then(setPost).catch(handle)
    fetchComments(postId).then(setComments).catch(handle)
  }, [postId, handle])

  useEffect(load, [load])

  // Pobieranie informacji o grze
  const gameId = post?.game

  useEffect(() => {
    if (!gameId) return

    let cancelled = false

    fetchGame(gameId)
      .then((data) => {
        if (!cancelled) setGame(data)
      })
      .catch(() => {
        if (!cancelled) setGame(null)
      })

    return () => {
      cancelled = true
    }
  }, [gameId])

  async function run(
    action: () => Promise<unknown>,
    after: () => void
  ) {
    try {
      await action()
      after()
    } catch (e) {
      handle(e)
    }
  }

  async function submit(e: FormEvent) {
    e.preventDefault()

    if (!text.trim() || busy) return

    setBusy(true)
    setError('')

    try {
      await addComment(postId, text.trim())
      setText('')
      load()
    } catch (e) {
      handle(e)
    } finally {
      setBusy(false)
    }
  }

  if (!post) {
    return (
      <main className="container">
        <Link to="/dyskusje" className="back">
          ← Dyskusje
        </Link>

        {error ? (
          <p className="error">{error}</p>
        ) : (
          <p className="muted">Ładowanie…</p>
        )}
      </main>
    )
  }

  return (
    <main className="container">
      <Link to="/dyskusje" className="back">
        ← Dyskusje
      </Link>

      {/* Nagłówek gry */}
      <section className="post-game-banner">
        <Link
          to={`/gry/${post.game}`}
          className="post-game-cover-link"
        >
          <img
            className="post-game-cover"
            src={thumb(post.game, game?.cover_url ?? null)}
            alt={post.game_name}
          />
        </Link>

        <div className="post-game-info">
          <p className="eyebrow">Dyskusja o grze</p>

          <Link
            to={`/gry/${post.game}`}
            className="post-game-title"
          >
            <h1>{post.game_name}</h1>
          </Link>

          <Link
            to={`/gry/${post.game}`}
            className="post-game-profile-btn"
          >
            Przejdź do profilu gry →
          </Link>
        </div>
      </section>

      {/* Główna karta posta */}
      <article className="post-detail-card">
        <div className="game-post-header">
          <UserIcon />

          <Link className="game-post-author" to={`/profil/${post.user}`}>{post.username}</Link>

          <span className="muted game-post-date">
            {fmtDate(post.created_at)}
          </span>
        </div>

        <h2 className="post-detail-title">
          {post.title}
        </h2>

        <p className="post-detail-content">
          {post.content}
        </p>

        <div className="post-detail-footer">
          <span className="post-detail-source">
            Źródło: Pupfish
          </span>

          {post.can_delete && (
            <button
              className="btn-small danger"
              onClick={() =>
                window.confirm('Usunąć ten post?') &&
                run(
                  () => deletePost(postId),
                  () => navigate('/dyskusje')
                )
              }
            >
              Usuń post
            </button>
          )}
        </div>
      </article>

      {/* Komentarze */}
      <section className="post-comments-section">
        <h2>Komentarze ({comments.length})</h2>

        {error && <p className="error">{error}</p>}

        {comments.length === 0 && (
          <div className="post-comments-empty">
            <span>💬</span>
            <h3>Nie ma jeszcze komentarzy</h3>
            <p className="muted">
              Dodaj pierwszy komentarz i rozpocznij rozmowę.
            </p>
          </div>
        )}

        <div className="post-comments-list">
          {comments.map((c) => (
            <article
              key={c.id}
              className="post-comment-card"
            >
              <div className="game-post-header">
                <UserIcon />

                <Link className="game-post-author" to={`/profil/${c.user}`}>{c.username}</Link>

                <span className="muted game-post-date">
                  {fmtDate(c.created_at)}
                </span>
              </div>

              <p className="post-comment-content">
                {c.comment}
              </p>

              {c.can_delete && (
                <div className="post-comment-actions">
                  <button
                    className="btn-small danger"
                    onClick={() =>
                      run(() => deleteComment(c.id), load)
                    }
                  >
                    Usuń
                  </button>
                </div>
              )}
            </article>
          ))}
        </div>

        {/* Dodawanie komentarza */}
        {isLoggedIn() ? (
          <form
            className="post-comment-form"
            onSubmit={submit}
          >
            <h3>Dołącz do dyskusji</h3>

            <textarea
              className="field"
              rows={4}
              placeholder="Dodaj komentarz…"
              value={text}
              onChange={(e) => setText(e.target.value)}
              required
            />

            <div className="post-comment-actions">
              <button
                className="btn-small"
                disabled={busy || !text.trim()}
              >
                {busy ? 'Dodawanie…' : 'Skomentuj'}
              </button>
            </div>
          </form>
        ) : (
          <div className="post-comments-empty">
            <p className="muted">
              <Link to="/login" className="back-home">
                Zaloguj się
              </Link>
              , aby dołączyć do dyskusji.
            </p>
          </div>
        )}
      </section>
    </main>
  )
}
