export function LoadError({ message, onRetry }: { message: string; onRetry: () => void }) {
  return (
    <div className="notice error" role="alert">
      <span>{message}</span>
      <button onClick={onRetry}>Try again</button>
    </div>
  );
}
