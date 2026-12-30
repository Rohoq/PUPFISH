import { Routes, Route } from 'react-router-dom'
import Layout from './components/Layout'
import Home from './pages/Home'
import Discover from './pages/Discover'
import Library from './pages/Library'
import Profile from './pages/Profile'
import Friends from './pages/Friends'
import Forum from './pages/Forum'
import Rankings from './pages/Rankings'
import PostDetail from './pages/PostDetail'
import NewPost from './pages/NewPost'
import Login from './pages/Login'
import Register from './pages/Register'
import Achievements from './pages/Achievements'
import GameProfile from './pages/GameProfile'
import PasswordResetRequest from './pages/PasswordResetRequest'
import UserProfile from './pages/UserProfile'
import MobileApp from './pages/MobileApp'

export default function App() {
  return (
    <Routes>
      <Route element={<Layout />}>
        <Route path="/" element={<Home />} />
        <Route path="/odkrywaj" element={<Discover />} />
        <Route path="/aplikacja-mobilna" element={<MobileApp />} />
        <Route path="/dyskusje" element={<Forum />} />
        <Route path="/dyskusje/nowy" element={<NewPost />} />
        <Route path="/dyskusje/:id" element={<PostDetail />} />
        <Route path="/rankingi" element={<Rankings />} />
        <Route path="/biblioteka" element={<Library />} />
        <Route path="/osiagniecia" element={<Achievements />} />
        <Route path="/profil" element={<Profile />} />
        <Route path="/profil/:id" element={<UserProfile />} />
        <Route path="/znajomi" element={<Friends />} />
        <Route path="/gry/:id" element={<GameProfile />} />
      </Route>
      <Route path="/login" element={<Login />} />
      <Route path="/odzyskaj-haslo" element={<PasswordResetRequest />} />
      <Route path="/register" element={<Register />} />
    </Routes>
  )
}
