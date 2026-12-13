import { act, fireEvent, render, screen } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { renderWithProviders } from '@/test/render';
import { useToast, type ToastInput } from './Toast';

function Trigger({ toast }: { toast: ToastInput }) {
  const api = useToast();
  return (
    <button type="button" onClick={() => api.show(toast)}>
      Show
    </button>
  );
}

afterEach(() => vi.useRealTimers());

describe('Toast', () => {
  it('announces calm messages politely and goes away after a while', () => {
    vi.useFakeTimers();
    renderWithProviders(
      <Trigger toast={{ tone: 'success', message: 'Saved.' }} />
    );
    fireEvent.click(screen.getByRole('button', { name: 'Show' }));
    const message = screen.getByText('Saved.');
    expect(message.closest('[aria-live]')).toHaveAttribute(
      'aria-live',
      'polite'
    );
    expect(
      screen.getByRole('region', { name: 'Messages' })
    ).toBeInTheDocument();
    act(() => {
      vi.advanceTimersByTime(8000);
    });
    expect(screen.queryByText('Saved.')).not.toBeInTheDocument();
  });

  it('pauses while someone reads it', () => {
    vi.useFakeTimers();
    renderWithProviders(
      <Trigger toast={{ tone: 'info', message: 'Heads up.', duration: 1000 }} />
    );
    fireEvent.click(screen.getByRole('button', { name: 'Show' }));
    const card = screen
      .getByText('Heads up.')
      .closest('.pw-toast') as HTMLElement;
    fireEvent.mouseEnter(card);
    act(() => {
      vi.advanceTimersByTime(5000);
    });
    expect(screen.getByText('Heads up.')).toBeInTheDocument();
    fireEvent.mouseLeave(card);
    act(() => {
      vi.advanceTimersByTime(1000);
    });
    expect(screen.queryByText('Heads up.')).not.toBeInTheDocument();
  });

  it('interrupts for problems and stays until dismissed', () => {
    vi.useFakeTimers();
    renderWithProviders(
      <Trigger toast={{ tone: 'danger', message: 'Not saved.' }} />
    );
    fireEvent.click(screen.getByRole('button', { name: 'Show' }));
    const message = screen.getByText('Not saved.');
    expect(message.closest('[aria-live]')).toHaveAttribute(
      'aria-live',
      'assertive'
    );
    act(() => {
      vi.advanceTimersByTime(60000);
    });
    fireEvent.click(screen.getByRole('button', { name: 'Dismiss' }));
    expect(screen.queryByText('Not saved.')).not.toBeInTheDocument();
  });

  it('needs a provider', () => {
    const spy = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    expect(() =>
      render(<Trigger toast={{ tone: 'info', message: 'x' }} />)
    ).toThrow();
    spy.mockRestore();
  });
});
