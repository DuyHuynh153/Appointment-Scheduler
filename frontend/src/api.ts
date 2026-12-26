export type Status = "SCHEDULED" | "CANCELLED" | "COMPLETED";

export interface Named {
  id: string;
  name: string;
}

export interface ServiceType extends Named {
  duration_minutes: number;
}

export interface Vehicle {
  id: string;
  vin: string;
  owner_name: string;
}

export interface Slot {
  start_time: string;
  end_time: string;
  available_technicians: number;
  available_bays: number;
}

export interface Appointment {
  id: string;
  vehicle_id: string;
  service_type_id: string;
  technician_id: string;
  bay_id: string;
  start_time: string;
  end_time: string;
  status: Status;
}

/** Everything needed to show names for one dealer's appointments. */
export interface Catalog {
  serviceTypes: ServiceType[];
  vehicles: Vehicle[];
  technicians: Named[];
  bays: Named[];
}

async function request<T>(path: string, init?: RequestInit): Promise<T> {
  let response: Response;
  try {
    response = await fetch(`/api/v1${path}`, init);
  } catch {
    throw new Error("Cannot reach the server. Check your connection and try again.");
  }
  if (!response.ok) {
    // The API sends {code, message, correlation_id}; a proxy may send anything.
    const body = await response.json().catch(() => null);
    throw new Error(body?.message ?? `The server returned an error (${response.status}).`);
  }
  return response.status === 204 ? (undefined as T) : response.json();
}

export const api = {
  dealers: () => request<Named[]>("/dealers"),

  async catalog(dealerId: string): Promise<Catalog> {
    const [serviceTypes, vehicles, technicians, bays] = await Promise.all([
      request<ServiceType[]>("/service-types"),
      request<Vehicle[]>(`/dealers/${dealerId}/vehicles`),
      request<Named[]>(`/dealers/${dealerId}/technicians`),
      request<Named[]>(`/dealers/${dealerId}/bays`),
    ]);
    return { serviceTypes, vehicles, technicians, bays };
  },

  async slots(dealerId: string, serviceTypeId: string, date: string): Promise<Slot[]> {
    const query = new URLSearchParams({
      dealer_id: dealerId,
      service_type_id: serviceTypeId,
      date,
    });
    return (await request<{ slots: Slot[] }>(`/availability?${query}`)).slots;
  },

  async appointments(dealerId: string, date: string, status: string): Promise<Appointment[]> {
    const query = new URLSearchParams({ dealer_id: dealerId });
    if (date) query.set("date", date);
    if (status) query.set("status", status);
    const items = await request<Appointment[]>(`/appointments?${query}`);
    return items.sort((a, b) => Date.parse(a.start_time) - Date.parse(b.start_time));
  },

  book: (body: {
    dealer_id: string;
    vehicle_id: string;
    service_type_id: string;
    start_time: string;
  }) =>
    request<Appointment>("/appointments", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(body),
    }),

  cancel: (id: string) => request<void>(`/appointments/${id}`, { method: "DELETE" }),
};
