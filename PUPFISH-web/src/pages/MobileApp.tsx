export default function MobileApp() {
  return (
    <main className="container">
      <p className="eyebrow">Pupfish na Androidzie</p>
      <h1 className="mobile-app-title">Aplikacja mobilna</h1>
      <section className="mobile-app-card">
        <div className="mobile-app-icon">
          <img src="/logo.png" alt="" />
        </div>
        <div className="mobile-app-copy">
          <h2>Pobierz Pupfish</h2>
          <p className="muted">Zainstaluj aplikację na telefonie z Androidem.</p>
        </div>
        <a className="btn-small mobile-app-download" href="/pupfish-mobile.apk" download>
          Pobierz APK
        </a>
      </section>
    </main>
  )
}
