import { useState, type FormEvent } from "react";
import { api, type Appointment, type Catalog } from "./api";
import { LoadError } from "./LoadError";
import { formatDay, formatLocal, formatRange, formatTime, todayUtc } from "./time";
import { useLoad } from "./useLoad";

const nameOf = (items: { id: string; name: string }[], id: string) =>
  items.find((item) => item.id === id)?.name ?? "Unknown";

export function BookingForm({ dealerId, catalog }: { dealerId: string; catalog: Catalog }) {
  const [vehicleId, setVehicleId] = useState("");
  const [serviceTypeId, setServiceTypeId] = useState("");
  const [date, setDate] = useState(todayUtc);
  const [startTime, setStartTime] = useState("");
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState("");
  const [booked, setBooked] = useState<Appointment>();

  const slots = useLoad(serviceTypeId && date ? `${serviceTypeId} ${date}` : null, () =>
    api.slots(dealerId, serviceTypeId, date),
  );
  const open = slots.data?.filter(
    (s) =>
      s.available_technicians > 0 &&
      s.available_bays > 0 &&
      Date.parse(s.start_time) > Date.now(),
  );
  const selected = open?.find((s) => s.start_time === startTime);

  // Any change to the form makes the last result out of date.
  function change(set: (value: string) => void, value: string) {
    set(value);
    setError("");
    setBooked(undefined);
  }

  async function submit(event: FormEvent) {
    event.preventDefault();
    if (!selected || !vehicleId || saving) return;
    setSaving(true);
    setError("");
    setBooked(undefined);
    try {
      setBooked(
        await api.book({
          dealer_id: dealerId,
          vehicle_id: vehicleId,
          service_type_id: serviceTypeId,
          start_time: selected.start_time,
        }),
      );
      setStartTime("");
    } catch (e) {
      setError((e as Error).message);
    } finally {
      setSaving(false);
      slots.reload(); // on a conflict too: someone else may have taken the slot
    }
  }

  return (
    <form onSubmit={submit}>
      <h2>Book an appointment</h2>
      <fieldset disabled={saving}>
        <div className="fields">
          <label>
            Vehicle
            <select required value={vehicleId} onChange={(e) => change(setVehicleId, e.target.value)}>
              <option value="">Choose a vehicle</option>
              {catalog.vehicles.map((v) => (
                <option key={v.id} value={v.id}>
                  {v.owner_name} ({v.vin})
                </option>
              ))}
            </select>
          </label>
          <label>
            Service
            <select
              required
              value={serviceTypeId}
              onChange={(e) => change(setServiceTypeId, e.target.value)}
            >
              <option value="">Choose a service</option>
              {catalog.serviceTypes.map((s) => (
                <option key={s.id} value={s.id}>
                  {s.name} ({s.duration_minutes} min)
                </option>
              ))}
            </select>
          </label>
          <label>
            Date (UTC)
            <input
              type="date"
              required
              min={todayUtc()}
              value={date}
              onChange={(e) => change(setDate, e.target.value)}
            />
          </label>
        </div>

        <h3>Start time (UTC)</h3>
        {!serviceTypeId || !date ? (
          <p className="muted">Choose a service and a date to see open times.</p>
        ) : null}
        {slots.loading && <p className="muted">Loading times…</p>}
        {slots.error && <LoadError message={slots.error} onRetry={slots.reload} />}
        {open?.length === 0 && <p className="muted">No open times on this date. Try another day.</p>}
        {open && open.length > 0 && (
          <div className="slots">
            {open.map((s) => (
              <label key={s.start_time} className="slot">
                <input
                  type="radio"
                  name="slot"
                  checked={s.start_time === startTime}
                  onChange={() => change(setStartTime, s.start_time)}
                />
                {formatTime(s.start_time)}
              </label>
            ))}
          </div>
        )}
      </fieldset>

      {error && (
        <p className="notice error" role="alert">
          {error}
        </p>
      )}
      {booked && (
        <p className="notice success" role="status">
          Booked for {formatDay(booked.start_time)}, {formatRange(booked)} UTC with{" "}
          {nameOf(catalog.technicians, booked.technician_id)} in {nameOf(catalog.bays, booked.bay_id)}.
        </p>
      )}

      <div className="submit">
        <button className="primary" disabled={!selected || !vehicleId || saving}>
          {saving ? "Booking…" : "Book appointment"}
        </button>
        {selected && (
          <span className="muted">
            {formatRange(selected)} UTC, starts {formatLocal(selected.start_time)} in your time zone
          </span>
        )}
      </div>
    </form>
  );
}
