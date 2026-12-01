import { NavLink, Outlet } from 'react-router-dom'

const links = [
  { to: '/', label: 'Start', end: true },
  { to: '/odkrywaj', label: 'Odkrywaj' },
  { to: '/biblioteka', label: 'Biblioteka' },
  { to: '/profil', label: 'Profil' },
]

export default function Layout() {
  return (
    <>
      <nav className="topnav">
        <span className="topnav-logo">🐟 PUPFISH</span>
        {links.map((l) => (
          <NavLink key={l.to} to={l.to} end={l.end} className={({ isActive }) => (isActive ? 'active' : '')}>
            {l.label}
          </NavLink>
        ))}
      </nav>
      <Outlet />
    </>
  )
}