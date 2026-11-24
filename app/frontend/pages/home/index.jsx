export default function Home({ app_name, rails_version }) {
  return (
    <main className="mx-auto flex min-h-screen max-w-2xl flex-col justify-center gap-4 p-8">
      <h1 className="text-3xl font-bold text-ink">{app_name} — price tracker</h1>
      <p className="text-ink/70">
        Project setup is complete. Product tracking, price checks and
        alerts arrive in features 001–004.
      </p>
      <p className="text-sm text-ink/50">Rails {rails_version}</p>
    </main>
  )
}
