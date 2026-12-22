import { useEffect, useState } from 'react'
import { Link, useNavigate, useParams } from 'react-router-dom'
import {
  fetchGame,
  fetchGamePlatforms,
  fetchGameNews,
  fetchGamePosts,
  fetchComments,
  fetchLibrary,
  addToLibrary,
  isLoggedIn,
  thumb,
  type Game,
  type GamePlatform,
  type SteamNews,
  type ForumPost,
  type PostComment,
} from '../api'
import { fmt10 } from '../utils'

// Wspólny typ dla postów Steam i Pupfish
type DiscussionPost = {
  id: string
  source: 'Steam' | 'Pupfish'
  author: string
  authorId?: number
  title: string
  content: string
  date: number
  url?: string
  commentsCount?: number
  recentComments?: PostComment[]
}

// Usuwanie HTML i BBCode z treści Steam
function cleanSteamText(contents: string): string {
  const cleaned = contents
    .replace(/\[img[^\]]*\][\s\S]*?\[\/img\]/gi, '')
    .replace(/\[previewyoutube[^\]]*\][\s\S]*?\[\/previewyoutube\]/gi, '')
    .replace(/\[\/?[a-z][^\]]*\]/gi, ' ')
    .replace(/\{STEAM_CLAN_IMAGE\}\S*/gi, '')

  const doc = new DOMParser().parseFromString(
    cleaned,
    'text/html'
  )

  doc.querySelectorAll('script, style').forEach(
    (el) => el.remove()
  )

  return (doc.body.textContent || '')
    .replace(/\s+/g, ' ')
    .trim()
}

function safeSteamUrl(url: string): string | undefined {
  try {
    const parsed = new URL(url)

    if (
      parsed.protocol === 'https:' ||
      parsed.protocol === 'http:'
    ) {
      return parsed.href
    }
  } catch {
    return undefined
  }

  return undefined
}

// Zamiana postów Steam na wspólny format
function mapSteamPost(post: SteamNews): DiscussionPost {
  return {
    id: `steam-${post.gid}`,
    source: 'Steam',
    author: post.author || post.feedlabel || 'Steam',
    title: post.title,
    content: cleanSteamText(post.contents || ''),
    date: post.date * 1000,
    url: safeSteamUrl(post.url),
  }
}

// Zamiana postów Pupfish na wspólny format
function mapPupfishPost(post: ForumPost): DiscussionPost {
  return {
    id: `pupfish-${post.id}`,
    source: 'Pupfish',
    author: post.username,
    authorId: post.user,
    title: post.title,
    content: post.content,
    date: new Date(post.created_at).getTime(),
    url: `/dyskusje/${post.id}`,
    commentsCount: post.comments_count ?? 0,
  }
}

// Wspólny wygląd posta
function DiscussionCard({ post }: { post: DiscussionPost }) {
  const body = (
    <>
      <div className="game-post-header">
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

        {post.source === 'Pupfish' && post.authorId ? (
          <Link className="game-post-author" to={`/profil/${post.authorId}`} onClick={(event) => event.stopPropagation()}>
            {post.author}
          </Link>
        ) : (
          <strong>{post.author}</strong>
        )}

        <span className="muted game-post-date">
          {new Date(post.date).toLocaleDateString('pl-PL')}
        </span>
      </div>

      {post.url ? (
        post.source === 'Steam' ? (
          <a className="game-post-title-link" href={post.url} target="_blank" rel="noopener noreferrer" onClick={(event) => event.stopPropagation()}>{post.title}</a>
        ) : (
          <Link className="game-post-title-link" to={post.url} onClick={(event) => event.stopPropagation()}>{post.title}</Link>
        )
      ) : <h3>{post.title}</h3>}

      {post.content && (
        <p className="game-post-preview">
          {post.content.length > 300
            ? `${post.content.slice(0, 300)}…`
            : post.content}
        </p>
      )}

      <div className="game-post-footer">
        {post.source === 'Pupfish' && (
          <span>
            💬 {post.commentsCount ?? 0} komentarzy
          </span>
        )}

        {post.url && (
          <span className="game-post-link">
            {post.source === 'Steam'
              ? 'Przeczytaj na Steam ↗'
              : 'Przejdź do dyskusji →'}
          </span>
        )}
      </div>

      {post.recentComments && post.recentComments.length > 0 && (
        <div className="game-post-comments">
          {post.recentComments.map((comment) => (
            <div className="game-post-comment" key={comment.id}>
              <Link to={`/profil/${comment.user}`} onClick={(event) => event.stopPropagation()}>{comment.username}</Link>
              <p>{comment.comment}</p>
            </div>
          ))}
        </div>
      )}

      <div className="game-post-source">
        Źródło: {post.source}
      </div>
    </>
  )

  return <article className="game-post-card">{body}</article>
}

export default function GameProfile() {
  const { id } = useParams()
  const navigate = useNavigate()
  const logged = isLoggedIn()

  const [profileResult, setProfileResult] = useState<{
    gameId: string | undefined
    logged: boolean
    game: Game | null
    platforms: GamePlatform[]
    inLibrary: boolean
    error: string
    platformError: string
    libraryError: string
  } | null>(null)

  const [discussionResult, setDiscussionResult] = useState<{
    gameId: string | undefined
    logged: boolean
    items: DiscussionPost[]
    steamError: string
    pupfishError: string
  } | null>(null)

  const [addedIds, setAddedIds] = useState<Set<number>>(
    new Set()
  )

  const [addingIds, setAddingIds] = useState<Set<number>>(
    new Set()
  )

  const [addError, setAddError] = useState<{
    gameId: number
    message: string
  } | null>(null)

  const profile =
    profileResult?.gameId === id &&
    profileResult?.logged === logged
      ? profileResult
      : null

  const discussion =
    discussionResult?.gameId === id &&
    discussionResult?.logged === logged
      ? discussionResult
      : null

  const loading = profile === null
  const discussionsLoading = discussion === null

  const game = profile?.game ?? null
  const platforms = profile?.platforms ?? []
  const posts = discussion?.items ?? []

  const inLibrary =
    !!game &&
    (profile?.inLibrary || addedIds.has(game.id))

  const adding = !!game && addingIds.has(game.id)

  // Pobieranie informacji o grze
  useEffect(() => {
    let cancelled = false

    async function load() {
      try {
        const gameData = await fetchGame(Number(id))

        if (cancelled) return

        const [platformResult, libraryResult] =
          await Promise.allSettled([
            fetchGamePlatforms(gameData.id),
            logged
              ? fetchLibrary()
              : Promise.resolve([]),
          ])

        if (cancelled) return

        setProfileResult({
          gameId: id,
          logged,
          game: gameData,

          platforms:
            platformResult.status === 'fulfilled'
              ? platformResult.value
              : [],

          inLibrary:
            libraryResult.status === 'fulfilled'
              ? libraryResult.value.some(
                  (i) => i.game === gameData.id
                )
              : false,

          error: '',

          platformError:
            platformResult.status === 'rejected'
              ? 'Nie udało się pobrać platform.'
              : '',

          libraryError:
            libraryResult.status === 'rejected'
              ? 'Nie udało się sprawdzić biblioteki.'
              : '',
        })
      } catch (e) {
        if (!cancelled) {
          setProfileResult({
            gameId: id,
            logged,
            game: null,
            platforms: [],
            inLibrary: false,
            error: (e as Error).message,
            platformError: '',
            libraryError: '',
          })
        }
      }
    }

    load()

    return () => {
      cancelled = true
    }
  }, [id, logged])

  // Pobieranie i łączenie postów Steam oraz Pupfish
  useEffect(() => {
    let cancelled = false

    async function loadDiscussions() {
      const [steamResult, pupfishResult] =
        await Promise.allSettled([
          fetchGameNews(Number(id), 10),
          fetchGamePosts(Number(id)),
        ])

      if (cancelled) return

      const steamPosts =
        steamResult.status === 'fulfilled'
          ? steamResult.value.news.map(mapSteamPost)
          : []

      const pupfishPosts =
        pupfishResult.status === 'fulfilled'
          ? await Promise.all(pupfishResult.value.slice(0, 10).map(async (post) => {
              const comments = post.comments_count > 0
                ? await fetchComments(post.id).catch(() => [] as PostComment[])
                : []
              return { ...mapPupfishPost(post), recentComments: comments.slice(-3) }
            }))
          : []

      // Wszystkie posty od najnowszych
      const combined = [
        ...steamPosts,
        ...pupfishPosts,
      ].sort((a, b) => b.date - a.date)

      if (cancelled) return

      setDiscussionResult({
        gameId: id,
        logged,
        items: combined,

        steamError:
          steamResult.status === 'rejected'
            ? 'Nie udało się pobrać publikacji ze Steam.'
            : '',

        pupfishError:
          pupfishResult.status === 'rejected'
            ? 'Nie udało się pobrać postów Pupfish.'
            : '',
      })
    }

    loadDiscussions()

    return () => {
      cancelled = true
    }
  }, [id, logged])

  // Dodawanie gry do biblioteki
  async function add() {
    if (!logged) {
      navigate('/login')
      return
    }

    if (!game || inLibrary || adding) return

    const gameId = game.id

    setAddingIds((prev) => new Set([...prev, gameId]))
    setAddError(null)

    try {
      await addToLibrary(gameId)

      setAddedIds((prev) => new Set([...prev, gameId]))
    } catch (e) {
      const msg = (e as Error).message

      if (msg === 'UNAUTHORIZED') {
        navigate('/login')
      } else if (msg === 'ALREADY_IN_LIBRARY') {
        setAddedIds((prev) => new Set([...prev, gameId]))
      } else {
        setAddError({
          gameId,
          message: msg,
        })
      }
    } finally {
      setAddingIds((prev) => {
        const next = new Set(prev)
        next.delete(gameId)
        return next
      })
    }
  }

  if (loading) {
    return (
      <main className="container">
        <p className="muted">Ładowanie profilu gry…</p>
      </main>
    )
  }

  if (!game) {
    return (
      <main className="container">
        <Link to="/odkrywaj" className="back-home">
          ← Wróć do odkrywania
        </Link>

        <p className="error">
          {profile?.error || 'Nie znaleziono gry.'}
        </p>
      </main>
    )
  }

  return (
    <main className="container">
      <Link to="/odkrywaj" className="back-home">
        ← Wróć do odkrywania gier
      </Link>

      {/* Główna karta gry */}
      <section className="game-profile-card">
        <div className="game-profile-main">
          <img
            className="game-profile-cover"
            src={thumb(game.id, game.cover_url)}
            alt={game.name}
          />

          <div className="game-profile-info">
            <p className="eyebrow">Profil gry</p>

            <h1>{game.name}</h1>

            <p className="muted">
              📅 Premiera: {game.release_date
                ? new Date(game.release_date)
                    .toLocaleDateString('pl-PL')
                : 'Brak danych'}
            </p>

            <div className="game-profile-ratings">
              <div className="game-rating-card critics">
                <span>⭐ Krytycy IGDB</span>

                <strong>
                  {game.critic_rating != null
                    ? `${fmt10(game.critic_rating)}/10`
                    : 'Brak ocen'}
                </strong>
              </div>

              <div className="game-rating-card players">
                <span>🐟 Gracze Pupfish</span>

                <strong>
                  {game.community_rating != null
                    ? `${fmt10(game.community_rating)}/10`
                    : 'Brak ocen'}
                </strong>

                <small>
                  Liczba ocen: {game.community_rating_count}
                </small>
              </div>
            </div>

            <button
              className={`btn-small game-library-btn ${
                inLibrary ? 'already-added' : ''
              }`}
              disabled={inLibrary || adding}
              onClick={add}
            >
              {inLibrary
                ? '✓ Już dodana'
                : adding
                  ? 'Dodawanie…'
                  : '+ Dodaj do biblioteki'}
            </button>

            {profile?.libraryError && (
              <p className="error">
                {profile.libraryError}
              </p>
            )}

            {addError?.gameId === game.id && (
              <p className="error">
                {addError.message}
              </p>
            )}
          </div>
        </div>

        {/* Dostępne platformy */}
        <div className="game-profile-platforms">
          <h3>Dostępne platformy</h3>

          {profile?.platformError ? (
            <p className="error">
              {profile.platformError}
            </p>
          ) : platforms.length > 0 ? (
            <div className="game-platform-list">
              {platforms.map((p) => (
                <span
                  className="game-platform-chip"
                  key={p.id}
                >
                  {p.platform_name}
                </span>
              ))}
            </div>
          ) : (
            <p className="muted">
              Brak informacji o dostępnych platformach.
            </p>
          )}
        </div>
      </section>

      {/* Dyskusje Steam i Pupfish */}
      <section className="game-discussions">
        <div className="game-discussions-head">
          <h2>Dyskusje o grze</h2>

          <Link
            className="btn-small"
            to={logged
              ? `/dyskusje/nowy?game=${game.id}`
              : '/login'}
          >
            + Dodaj post
          </Link>
        </div>

        {discussion?.steamError && (
          <p className="muted">
            {discussion.steamError}
          </p>
        )}

        {discussion?.pupfishError && (
          <p className="muted">
            {discussion.pupfishError}
          </p>
        )}


        {discussionsLoading ? (
          <div className="game-discussions-empty">
            <p className="muted">
              Ładowanie postów…
            </p>
          </div>
        ) : posts.length === 0 ? (
          <div className="game-discussions-empty">
            <div className="game-discussions-empty-icon">
              💬
            </div>

            <h3>Brak dostępnych postów</h3>

            <p className="muted">
              Rozpocznij rozmowę o tej grze!
            </p>

            <Link
              className="btn-small"
              to={logged
                ? `/dyskusje/nowy?game=${game.id}`
                : '/login'}
            >
              + Dodaj post
            </Link>
          </div>
        ) : (
          <div className="game-discussion-groups">
            {posts.some((post) => post.source === 'Pupfish') && (
              <section>
                <h3>Dyskusje społeczności</h3>
                <div className="game-posts-list">
                  {posts.filter((post) => post.source === 'Pupfish').map((post) => <DiscussionCard key={post.id} post={post} />)}
                </div>
              </section>
            )}
            {posts.some((post) => post.source === 'Steam') && (
              <section>
                <h3>Aktualności Steam</h3>
                <div className="game-posts-list">
                  {posts.filter((post) => post.source === 'Steam').map((post) => <DiscussionCard key={post.id} post={post} />)}
                </div>
              </section>
            )}
          </div>
        )}
      </section>
    </main>
  )
}
