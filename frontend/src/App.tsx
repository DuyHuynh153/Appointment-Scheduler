import { useState } from "react";
import { api } from "./api";
import { AppointmentList } from "./AppointmentList";
import { BookingForm } from "./BookingForm";
import { LoadError } from "./LoadError";
import { ThemeSwitch } from "./ThemeSwitch";
import { useLoad } from "./useLoad";

export function App() {
  const [view, setView] = useState<"book" | "list">("book");
  const [chosenDealer, setChosenDealer] = useState("");

  const dealers = useLoad("dealers", api.dealers);
  const dealerId = chosenDealer || dealers.data?.[0]?.id || "";
  const catalog = useLoad(dealerId || null, () => api.catalog(dealerId));

  return (
    <>
      <header>
        <div className="wrap">
          <h1>Service appointments</h1>
          <label className="dealer">
            Dealer
            <select
              value={dealerId}
              disabled={!dealers.data?.length}
              onChange={(e) => setChosenDealer(e.target.value)}
            >
              {dealers.data?.map((d) => (
                <option key={d.id} value={d.id}>
                  {d.name}
                </option>
              ))}
            </select>
          </label>
          <ThemeSwitch />
          <nav>
            <button
              aria-current={view === "book" ? "page" : undefined}
              onClick={() => setView("book")}
            >
              Book
            </button>
            <button
              aria-current={view === "list" ? "page" : undefined}
              onClick={() => setView("list")}
            >
              Appointments
            </button>
          </nav>
        </div>
      </header>

      <main className="wrap">
        {dealers.error && (
          <LoadError message={dealers.error} onRetry={dealers.reload} />
        )}
        {catalog.error && (
          <LoadError message={catalog.error} onRetry={catalog.reload} />
        )}
        {(dealers.loading || catalog.loading) && (
          <p className="muted">Loading…</p>
        )}
        {dealers.data?.length === 0 && (
          <p>
            There are no dealers yet. Load the sample data with{" "}
            <code>docker compose exec api python scripts/seed.py</code>, then
            reload this page.
          </p>
        )}
        {/* The key resets each view's selections when the dealer changes. */}
        {catalog.data &&
          (view === "book" ? (
            <BookingForm
              key={dealerId}
              dealerId={dealerId}
              catalog={catalog.data}
            />
          ) : (
            <AppointmentList
              key={dealerId}
              dealerId={dealerId}
              catalog={catalog.data}
            />
          ))}
      </main>
      <footer className="wrap muted">
        UI version: {import.meta.env.VITE_APP_VERSION ?? "dev"}
      </footer>
    </>
  );
}
