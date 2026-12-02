import { useCallback, useEffect, useState, type FormEvent } from 'react'
import { Link, useNavigate, useParams } from 'react-router-dom'
import {
  addComment, deleteComment, deletePost, fetchComments, fetchPost, isLoggedIn,
  type ForumPost, type PostComment,
} from '../api'
import { fmtDate } from '../utils'

export default function PostDetail() {
  const postId = Number(useParams().id)
  const [post, setPost] = useState<ForumPost | null>(null)
  const [comments, setComments] = useState<PostComment[]>([])
  const [text, setText] = useState('')
  const [error, setError] = useState('')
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

  async function run(action: () => Promise<unknown>, after: () => void) {
    try {
      await action()
      after()
    } catch (e) {
      handle(e)
    }
  }

  function submit(e: FormEvent) {
    e.preventDefault()
    if (!text.trim()) return
    run(() => addComment(postId, text.trim()), () => { setText(''); load() })
  }

  if (!post) {
    return (
      <main className="container">
        <Link to="/dyskusje" className="back">← Dyskusje</Link>
        {error ? <p className="error">{error}</p> : <p className="muted">Ładowanie…</p>}
      </main>
    )
  }

  return (
    <main className="container">
      <Link to="/dyskusje" className="back">← Dyskusje</Link>

      <div className="post-meta">
        <span className="post-user">{post.username}</span>
        <span className="muted">{fmtDate(post.created_at)}</span>
      </div>
      <h1>{post.title}</h1>
      <p className="muted">{post.game_name}</p>
      <p className="post-content">{post.content}</p>

      {post.can_delete && (
        <button
          className="btn-small danger"
          onClick={() =>
            window.confirm('Usunąć ten post?') &&
            run(() => deletePost(postId), () => navigate('/dyskusje'))
          }
        >
          Usuń post
        </button>
      )}

      <h2>Komentarze ({comments.length})</h2>
      {error && <p className="error">{error}</p>}
      {comments.length === 0 && <p className="muted">Brak komentarzy.</p>}

      <div className="list">
        {comments.map((c) => (
          <div key={c.id} className="row">
            <div>
              <strong>{c.username}</strong> <span className="muted">{fmtDate(c.created_at)}</span>
              <p className="post-content">{c.content}</p>
            </div>
            {c.can_delete && (
              <button className="btn-small danger" onClick={() => run(() => deleteComment(c.id), load)}>
                Usuń
              </button>
            )}
          </div>
        ))}
      </div>

      {isLoggedIn() ? (
        <form className="post-form" onSubmit={submit}>
          <textarea
            className="field"
            rows={3}
            placeholder="Dodaj komentarz…"
            value={text}
            onChange={(e) => setText(e.target.value)}
          />
          <button className="btn-small">Skomentuj</button>
        </form>
      ) : (
        <p className="muted"><Link to="/login"><u>Zaloguj się</u></Link>, aby komentować.</p>
      )}
    </main>
  )
}