import type { Achievement } from '../api'

type Props = {
  achievement: Achievement
}

export default function AchievementBadge({ achievement }: Props) {
  return (
    <div
      className={`achievement-badge ${
        achievement.unlocked
          ? `unlocked ${achievement.color}`
          : 'locked'
      }`}
      title={achievement.title}
      role="img"
      aria-label={`${achievement.title} – ${
        achievement.unlocked ? 'zdobyta' : 'niezdobyta'
      }`}
    >
      <span>{achievement.icon}</span>
    </div>
  )
}