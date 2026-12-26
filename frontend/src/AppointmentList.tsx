import { useState } from "react";
import { api, type Appointment, type Catalog, type Status } from "./api";
import { LoadError } from "./LoadError";
import { formatDay, formatRange } from "./time";
import { useLoad } from "./useLoad";

const STATUS_LABELS: Record<Status, string> = {
  SCHEDULED: "Scheduled",
  CANCELLED: "Cancelled",
  COMPLETED: "Completed",
};

const byId = <T extends { id: string }>(items: T[]) => new Map(items.map((i) => [i.id, i]));

export function AppointmentList({ dealerId, catalog }: { dealerId: string; catalog: Catalog }) {
  const [date, setDate] = useState("");
  const [status, setStatus] = useState<Status | "">("SCHEDULED");
  const [cancelling, setCancelling] = useState("");
  const [error, setError] = useState("");

  const list = useLoad(`${date} ${status}`, () => api.appointments(dealerId, date, status));

  const vehicles = byId(catalog.vehicles);
  const services = byId(catalog.serviceTypes);
  const technicians = byId(catalog.technicians);
  const bays = byId(catalog.bays);

  async function cancel(appointment: Appointment) {
    const owner = vehicles.get(appointment.vehicle_id)?.owner_name ?? "this vehicle";
    const when = `${formatDay(appointment.start_time)}, ${formatRange(appointment)} UTC`;
    if (!window.confirm(`Cancel the appointment for ${owner} on ${when}?`)) return;
    setCancelling(appointment.id);
    setError("");
    try {
      await api.cancel(appointment.id);
    } catch (e) {
      setError((e as Error).message);
    } finally {
      setCancelling("");
      list.reload();
    }
  }

  return (
    <section>
      <h2>Appointments</h2>
      <div className="fields">
        <label>
          Date (UTC)
          <input type="date" value={date} onChange={(e) => setDate(e.target.value)} />
        </label>
        <label>
          Status
          <select value={status} onChange={(e) => setStatus(e.target.value as Status | "")}>
            <option value="">All</option>
            {Object.entries(STATUS_LABELS).map(([value, label]) => (
              <option key={value} value={value}>
                {label}
              </option>
            ))}
          </select>
        </label>
        {date && (
          <button className="clear" onClick={() => setDate("")}>
            Show all dates
          </button>
        )}
      </div>

      {error && (
        <p className="notice error" role="alert">
          {error}
        </p>
      )}
      {list.error && <LoadError message={list.error} onRetry={list.reload} />}
      {list.loading && <p className="muted">Loading appointments…</p>}
      {list.data?.length === 0 && <p className="muted">No appointments match these filters.</p>}
      {list.data && list.data.length > 0 && (
        <div className="table">
          <table>
            <thead>
              <tr>
                <th>Date</th>
                <th>Time (UTC)</th>
                <th>Vehicle</th>
                <th>Service</th>
                <th>Technician</th>
                <th>Bay</th>
                <th>Status</th>
                <th>
                  <span className="sr-only">Actions</span>
                </th>
              </tr>
            </thead>
            <tbody>
              {list.data.map((a) => (
                <tr key={a.id}>
                  <td>{formatDay(a.start_time)}</td>
                  <td>{formatRange(a)}</td>
                  <td>
                    {vehicles.get(a.vehicle_id)?.owner_name}
                    <small>{vehicles.get(a.vehicle_id)?.vin}</small>
                  </td>
                  <td>{services.get(a.service_type_id)?.name}</td>
                  <td>{technicians.get(a.technician_id)?.name}</td>
                  <td>{bays.get(a.bay_id)?.name}</td>
                  <td>
                    <span className={`status ${a.status.toLowerCase()}`}>
                      {STATUS_LABELS[a.status]}
                    </span>
                  </td>
                  <td>
                    {a.status === "SCHEDULED" && (
                      <button disabled={cancelling !== ""} onClick={() => cancel(a)}>
                        {cancelling === a.id ? "Cancelling…" : "Cancel"}
                      </button>
                    )}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </section>
  );
}
