import { useState, type FormEvent } from 'react'
import { Link } from 'react-router-dom'
import { requestPasswordReset } from '../api'

export default function PasswordResetRequest() {
  const [email, setEmail] = useState('')
  const [error, setError] = useState('')
  const [success, setSuccess] = useState('')
  const [loading, setLoading] = useState(false)

  async function onSubmit(event: FormEvent) {
    event.preventDefault()
    if (loading) return
    setError('')
    setSuccess('')
    setLoading(true)
    try {
      const response = await requestPasswordReset(email.trim())
      setSuccess(response.detail)
    } catch (reason) {
      setError((reason as Error).message)
    } finally {
      setLoading(false)
    }
  }

  return (
    <main className="container">
      <Link to="/login" className="back-home">← Wróć do logowania</Link>
      <h2>Odzyskiwanie hasła</h2>
      <p className="muted">Podaj adres e-mail powiązany z kontem. Wyślemy na niego jednorazowy link.</p>
      <form onSubmit={onSubmit} style={{ display: 'grid', gap: 12, maxWidth: 360 }}>
        <input
          className="search"
          type="email"
          autoComplete="email"
          required
          placeholder="E-mail"
          value={email}
          onChange={(event) => setEmail(event.target.value)}
        />
        <button className="btn-small" type="submit" disabled={loading}>
          {loading ? 'Wysyłanie…' : 'Wyślij link do zmiany hasła'}
        </button>
        {error && <p className="error" role="alert">{error}</p>}
        {success && <p className="muted" role="status">{success}</p>}
      </form>
    </main>
  )
}
