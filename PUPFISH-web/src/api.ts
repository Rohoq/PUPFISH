export type Game = {
    id: number
    name: string
    release_date: string
    rating: number | null
    aggregated_rating: number
    steam_app_id: string | null
    cover_url: string | null
    critic_rating: number | null          // 0-10
    community_rating: number | null       // 0-10
    community_rating_count: number
  }
  
  export type LibraryEntry = {
    id: number
    game: number
    game_name: string
    game_release_date: string
    game_cover_url: string | null
    rating: number | null
    state: 'playing' | 'completed' | 'dropped'
    is_favorite: boolean
  }
  
  export type Paged<T> = {
    count: number
    next: string | null
    previous: string | null
    results: T[]
  }

  const API_BASE_URL = (import.meta.env.VITE_API_BASE_URL || 'https://pupfish.onrender.com').replace(/\/$/, '')
  const apiUrl = (path: string) => `${API_BASE_URL}${path}`
  
  export const STATE_LABELS: Record<LibraryEntry['state'], string> = {
    playing: 'Gram',
    completed: 'Ukończona',
    dropped: 'Porzucona',
  }
  
  export const thumb = (gameId: number, url: string | null) =>
    url ?? apiUrl(`/api/games/${gameId}/thumbnail/`)
  
  // ---------- tokeny ----------
  export const isLoggedIn = () => !!localStorage.getItem('access')
  
  export function logout() {
    localStorage.removeItem('access')
    localStorage.removeItem('refresh')
  }
  
  async function readError(res: Response): Promise<string> {
    try {
      const data = await res.json()
      return Object.values(data).flat().join(' ') || `Błąd ${res.status}`
    } catch {
      return `Błąd ${res.status}`
    }
  }
  
  export async function login(identifier: string, password: string) {
    const res = await fetch(apiUrl('/api/login/'), {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ username: identifier, password }),
    })
    if (!res.ok) throw new Error('Nieprawidłowe dane logowania')
    const { access, refresh } = await res.json()
    localStorage.setItem('access', access)
    localStorage.setItem('refresh', refresh)
  }
  
  export async function register(username: string, email: string, password: string) {
    const res = await fetch(apiUrl('/api/register/'), {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ username, email, password }),
    })
    if (!res.ok) throw new Error(await readError(res))
  }

  export async function requestPasswordReset(email: string) {
    const res = await fetch(apiUrl('/api/password-reset/'), {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email }),
    })
    if (!res.ok) throw new Error(await readError(res))
    return res.json() as Promise<{ detail: string }>
  }
  
  async function refreshToken(): Promise<boolean> {
    const refresh = localStorage.getItem('refresh')
    if (!refresh) return false
    const res = await fetch(apiUrl('/api/token/refresh/'), {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ refresh }),
    })
    if (!res.ok) return false
    localStorage.setItem('access', (await res.json()).access)
    return true
  }
  
  export async function authFetch(url: string, init: RequestInit = {}): Promise<Response> {
    const send = () =>
      fetch(apiUrl(url), {
        ...init,
        headers: {
          'Content-Type': 'application/json',
          ...init.headers,
          Authorization: `Bearer ${localStorage.getItem('access')}`,
        },
      })
    let res = await send()
    if (res.status === 401 && (await refreshToken())) res = await send()
    if (res.status === 401) logout()
    return res
  }
  
  // ---------- gry ----------
export type GameSort = 'critics' | 'players'

export type GameOrder = 'desc' | 'asc'

export async function fetchGames(
  q = '',
  page = 1,
  sort: GameSort = 'critics',
  order: GameOrder = 'desc',
): Promise<Paged<Game>> {
  const res = await fetch(
    apiUrl(`/api/games/?search=${encodeURIComponent(q)}&page=${page}&sort=${sort}&order=${order}`),
  )
  if (!res.ok) throw new Error(`Błąd ${res.status}`)
  return res.json()
}
  
  // ---------- biblioteka ----------
  export async function fetchLibrary(): Promise<LibraryEntry[]> {
    const all: LibraryEntry[] = []
    for (let page = 1; ; page++) {
      const res = await authFetch(`/api/library/?page=${page}`)
      if (res.status === 401) throw new Error('UNAUTHORIZED')
      if (!res.ok) throw new Error(await readError(res))
      const data: Paged<LibraryEntry> = await res.json()
      all.push(...data.results)
      if (!data.next) return all
    }
  }
  
  export async function addToLibrary(gameId: number, state: LibraryEntry['state'] = 'playing') {
    const res = await authFetch('/api/library/', {
      method: 'POST',
      body: JSON.stringify({ game: gameId, state }),
    })
  
    if (res.status === 401) throw new Error('UNAUTHORIZED')
  
    if (res.status === 400) {
      const data = await res.clone().json().catch(() => null)
  
      if (data?.code === 'already_in_library') {
        throw new Error('ALREADY_IN_LIBRARY')
      }
    }
  
    if (!res.ok) throw new Error(await readError(res))
  }
  
  export async function updateLibraryState(id: number, state: LibraryEntry['state']) {
    const res = await authFetch(`/api/library/${id}/`, {
      method: 'PATCH',
      body: JSON.stringify({ state }),
    })
    if (!res.ok) throw new Error(await readError(res))
  }

  export async function updateLibraryRating(id: number, rating: number | null) {
    const res = await authFetch(`/api/library/${id}/`, {
      method: 'PATCH',
      body: JSON.stringify({ rating }),
    })
    if (res.status === 401) throw new Error('UNAUTHORIZED')
    if (!res.ok) throw new Error(await readError(res))
  }
  
  export async function updateLibraryFavorite(
    id: number,
    isFavorite: boolean
  ): Promise<LibraryEntry> {
    const res = await authFetch(`/api/library/${id}/`, {
      method: 'PATCH',
      body: JSON.stringify({ is_favorite: isFavorite }),
    })
  
    if (res.status === 401) throw new Error('UNAUTHORIZED')
    if (!res.ok) throw new Error(await readError(res))
  
    return res.json()
  }

  export async function removeFromLibrary(id: number) {
    const res = await authFetch(`/api/library/${id}/`, { method: 'DELETE' })
    if (!res.ok) throw new Error(await readError(res))
  }

  export type Profile = {
    id: number
    username: string
    date_joined: string
    library_count: number
    friends_count: number
    is_self: boolean
    friendship: null | { status: 'pending' | 'accepted'; direction: 'incoming' | 'outgoing' }
  }

export async function fetchUserProfile(id: number): Promise<Profile> {
  const res = await fetch(apiUrl(`/api/users/${id}/`))
  if (!res.ok) throw new Error(await readError(res))
  return res.json()
}

export const fetchUserLibrary = (id: number) =>
  fetchAllPublic<LibraryEntry>(`/api/users/${id}/library/`)

export async function fetchUserAchievements(id: number): Promise<AchievementsData> {
  const res = await fetch(apiUrl(`/api/users/${id}/achievements/`))
  if (!res.ok) throw new Error(await readError(res))
  return res.json()
}
  
  export type UserSummary = { id: number; username: string }
  
  export type Friendship = {
    user: UserSummary
    status: 'pending' | 'accepted'
    direction: 'incoming' | 'outgoing'
    created_at: string
  }
  
  async function fetchAllAuth<T>(url: string): Promise<T[]> {
    const all: T[] = []
    const sep = url.includes('?') ? '&' : '?'
    for (let page = 1; ; page++) {
      const res = await authFetch(`${url}${sep}page=${page}`)
      if (res.status === 401) throw new Error('UNAUTHORIZED')
      if (!res.ok) throw new Error(await readError(res))
      const data: Paged<T> = await res.json()
      all.push(...data.results)
      if (!data.next) return all
    }
  }
  
  export async function fetchMe(): Promise<Profile> {
    const res = await authFetch('/api/users/me/')
    if (res.status === 401) throw new Error('UNAUTHORIZED')
    if (!res.ok) throw new Error(await readError(res))
    return res.json()
  }
  
  export async function renameMe(username: string): Promise<Profile> {
    const res = await authFetch('/api/users/me/', {
      method: 'PATCH',
      body: JSON.stringify({ username }),
    })
    if (!res.ok) throw new Error(await readError(res))
    return res.json()
  }
  
  export const fetchFriends = (status: 'accepted' | 'pending', direction?: 'incoming' | 'outgoing') =>
    fetchAllAuth<Friendship>(
      `/api/users/friends/?status=${status}${direction ? `&direction=${direction}` : ''}`,
    )
  
  export async function searchUsers(q: string): Promise<UserSummary[]> {
    const res = await authFetch(`/api/users/?search=${encodeURIComponent(q)}`)
    if (res.status === 401) throw new Error('UNAUTHORIZED')
    if (!res.ok) throw new Error(await readError(res))
    const data: Paged<UserSummary> = await res.json()
    return data.results
  }
  
  export async function sendFriendRequest(id: number) {
    const res = await authFetch(`/api/users/${id}/friendship/`, { method: 'POST' })
    if (!res.ok) throw new Error(await readError(res))
  }
  
  export async function acceptFriend(id: number) {
    const res = await authFetch(`/api/users/${id}/friendship/`, {
      method: 'PATCH',
      body: JSON.stringify({ action: 'accept' }),
    })
    if (!res.ok) throw new Error(await readError(res))
  }
  
  export async function removeFriend(id: number) {
    const res = await authFetch(`/api/users/${id}/friendship/`, { method: 'DELETE' })
    if (!res.ok) throw new Error(await readError(res))
  }

  // forum dyskusyjne
export type ForumPost = {
  id: number
  title: string
  content: string
  game: number
  game_name: string
  username: string
  created_at: string
  can_delete: boolean
  comments_count: number
  user: number
}

export type PostComment = {
  id: number
  post: number
  comment: string
  user: number
  username: string
  created_at: string
  can_delete: boolean
}

export type GameComment = {
  id: number
  game: number
  comment: string
  user: number
  username: string
  created_at: string
  can_delete: boolean
}

async function fetchAllPublic<T>(url: string): Promise<T[]> {
  const all: T[] = []
  const sep = url.includes('?') ? '&' : '?'
  for (let page = 1; ; page++) {
    const res = await fetch(apiUrl(`${url}${sep}page=${page}`))
    if (!res.ok) throw new Error(await readError(res))
    const data: Paged<T> = await res.json()
    all.push(...data.results)
    if (!data.next) return all
  }
}

export const fetchPosts = () => fetchAllPublic<ForumPost>('/api/posts/')

export async function fetchPost(id: number): Promise<ForumPost> {
  const res = await fetch(apiUrl(`/api/posts/${id}/`))
  if (!res.ok) throw new Error(await readError(res))
  return res.json()
}

export async function createPost(body: { title: string; content: string; game: number }): Promise<ForumPost> {
  const res = await authFetch('/api/posts/', { method: 'POST', body: JSON.stringify(body) })
  if (res.status === 401) throw new Error('UNAUTHORIZED')
  if (!res.ok) throw new Error(await readError(res))
  return res.json()
}

export async function deletePost(id: number) {
  const res = await authFetch(`/api/posts/${id}/`, { method: 'DELETE' })
  if (res.status === 401) throw new Error('UNAUTHORIZED')
  if (!res.ok) throw new Error(await readError(res))
}

export const fetchComments = async (postId: number) =>
  (await fetchAllPublic<PostComment>(`/api/post-comments/?post=${postId}`))
    .filter((c) => c.post === postId)   // zabezpieczenie, gdyby widok nie filtrował

export const fetchGameComments = async (gameId: number) =>
  (await fetchAllPublic<GameComment>(`/api/game-comments/?game=${gameId}`))
    .sort((a, b) => Date.parse(b.created_at) - Date.parse(a.created_at))

export async function addGameComment(gameId: number, comment: string): Promise<GameComment> {
  const res = await authFetch('/api/game-comments/', {
    method: 'POST',
    body: JSON.stringify({ game: gameId, comment }),
  })
  if (res.status === 401) throw new Error('UNAUTHORIZED')
  if (!res.ok) throw new Error(await readError(res))
  return res.json()
}

export async function deleteGameComment(id: number) {
  const res = await authFetch(`/api/game-comments/${id}/`, { method: 'DELETE' })
  if (res.status === 401) throw new Error('UNAUTHORIZED')
  if (!res.ok) throw new Error(await readError(res))
}

export async function addComment(postId: number, content: string): Promise<PostComment> {
  const res = await authFetch('/api/post-comments/', {
    method: 'POST',
    body: JSON.stringify({ post: postId, comment: content }),
  })
  if (res.status === 401) throw new Error('UNAUTHORIZED')
  if (!res.ok) throw new Error(await readError(res))
  return res.json()
}

export async function deleteComment(id: number) {
  const res = await authFetch(`/api/post-comments/${id}/`, { method: 'DELETE' })
  if (res.status === 401) throw new Error('UNAUTHORIZED')
  if (!res.ok) throw new Error(await readError(res))
}

// rekomendacje gier
export type Recommendation = Game & {
  recommendation_reason: string
  critic_rating: number | null
}

export async function fetchRecommendations(): Promise<Recommendation[]> {
  const res = await authFetch('/api/recommendations/')
  if (res.status === 401) throw new Error('UNAUTHORIZED')
  if (!res.ok) throw new Error(await readError(res))
  const data = await res.json()
  return Array.isArray(data) ? data : data.results ?? []
}

// rankingi
export type RankedGame = {
  id: number
  name: string
  release_date: string
  rating: number
  rating_count: number
  cover_url: string | null
}

export async function fetchTopRated(): Promise<RankedGame[]> {
  const res = await fetch(apiUrl('/api/rankings/top-rated/'))
  if (!res.ok) throw new Error(`Błąd ${res.status}`)
  const data = await res.json()
  return Array.isArray(data) ? data : data.results ?? []
}

// ---------- osiągnięcia ----------

export type Achievement = {
  key: string
  title: string
  description: string
  category: 'library' | 'ratings' | 'forum' | 'social'
  metric: string
  target: number
  icon: string
  color: string
  progress: number
  unlocked: boolean
  unlocked_at: string | null
}

export type AchievementsData = {
  total: number
  unlocked_count: number
  achievements: Achievement[]
}

export async function fetchAchievements(): Promise<AchievementsData> {
  const res = await authFetch('/api/achievements/')

  if (res.status === 401) throw new Error('UNAUTHORIZED')
  if (!res.ok) throw new Error(await readError(res))

  return res.json()
}

// ---------- profil gry ----------

export type GamePlatform = {
  id: number
  game: number
  game_name: string
  platform: number
  platform_name: string
}

export async function fetchGame(id: number): Promise<Game> {
  const res = await fetch(apiUrl(`/api/games/${id}/`))

  if (!res.ok) throw new Error(await readError(res))

  return res.json()
}

export async function fetchGamePlatforms(gameId: number): Promise<GamePlatform[]> {
  const all: GamePlatform[] = []

  for (let page = 1; ; page++) {
    const res = await fetch(
      apiUrl(`/api/game-platforms/?game=${gameId}&page=${page}`)
    )

    if (!res.ok) throw new Error(await readError(res))

    const data = await res.json()

    if (Array.isArray(data)) return data

    all.push(...data.results)

    if (!data.next) return all
  }
}

export const fetchGamePosts = (gameId: number) =>
  fetchAllPublic<ForumPost>(`/api/posts/?game=${gameId}`)

// ---------- posty ze Steam ----------

export type SteamNews = {
  gid: string
  title: string
  url: string
  author: string
  contents: string
  date: number
  feedlabel: string
  feedname: string
}

export type SteamNewsResponse = {
  game: string
  steam_app_id: string
  news: SteamNews[]
}

export async function fetchGameNews(
  gameId: number,
  count = 10
): Promise<SteamNewsResponse> {
  const res = await fetch(
    apiUrl(`/api/games/${gameId}/news/?count=${count}`)
  )

  if (!res.ok) throw new Error(await readError(res))

  return res.json()
}
