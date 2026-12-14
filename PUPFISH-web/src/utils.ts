export const fmtDate = (iso: string) =>
    new Date(iso).toLocaleDateString('pl-PL', { day: '2-digit', month: '2-digit', year: 'numeric' })

// skala na 10
export const fmtRating100 = (value: number | null | undefined) =>
  value == null ? 'Brak ocen' : `${(value / 10).toFixed(1)}/10`