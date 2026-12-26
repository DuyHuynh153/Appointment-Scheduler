// Business hours and the API's `date` filters are in UTC, so the UI shows UTC.

export const todayUtc = () => new Date().toISOString().slice(0, 10);

const time = new Intl.DateTimeFormat("en-GB", { timeStyle: "short", timeZone: "UTC" });
const day = new Intl.DateTimeFormat("en-GB", {
  weekday: "short",
  day: "numeric",
  month: "short",
  year: "numeric",
  timeZone: "UTC",
});
const local = new Intl.DateTimeFormat("en-GB", {
  weekday: "short",
  hour: "2-digit",
  minute: "2-digit",
});

export const formatTime = (iso: string) => time.format(new Date(iso));
export const formatDay = (iso: string) => day.format(new Date(iso));
export const formatRange = (item: { start_time: string; end_time: string }) =>
  `${formatTime(item.start_time)}–${formatTime(item.end_time)}`;
export const formatLocal = (iso: string) => local.format(new Date(iso));
