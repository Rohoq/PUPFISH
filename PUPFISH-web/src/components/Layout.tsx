import { NavLink, Outlet } from 'react-router-dom'

const links = [
  { to: '/', label: 'Start', end: true },
  { to: '/odkrywaj', label: 'Odkrywaj' },
  { to: '/dyskusje', label: 'Dyskusje' },
  { to: '/rankingi', label: 'Rankingi' },
  { to: '/biblioteka', label: 'Biblioteka' },
  { to: '/profil', label: 'Profil' },
]

export default function Layout() {
  return (
    <>
      <nav className="topnav">
        <span className="logo"><img src="/logo.png" className="logo-img" alt="" /></span>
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