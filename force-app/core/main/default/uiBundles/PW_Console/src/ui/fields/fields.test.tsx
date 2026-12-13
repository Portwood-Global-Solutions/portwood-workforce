import { screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { useState, type ReactElement } from 'react';
import { describe, expect, it, vi } from 'vitest';
import { renderWithProviders } from '@/test/render';
import { expectNoAxeViolations } from '@/test/axe';
import { CheckboxField } from './CheckboxField';
import { DateField } from './DateField';
import { FileField } from './FileField';
import { NumberField } from './NumberField';
import { RadioCards } from './RadioCards';
import { SelectField } from './SelectField';
import { TextAreaField } from './TextAreaField';
import { TextField } from './TextField';
import { TimeField } from './TimeField';

function Controlled<T>({
  initial,
  render,
}: {
  initial: T;
  render: (value: T, set: (v: T) => void) => ReactElement;
}) {
  const [value, setValue] = useState(initial);
  return render(value, setValue);
}

describe('fields', () => {
  it('passes the keyboard hint to the text box only when it is given', () => {
    renderWithProviders(
      <form>
        <TextField
          name="code"
          label="Code"
          inputMode="numeric"
          value=""
          onChange={vi.fn()}
        />
        <TextField name="town" label="Town" value="" onChange={vi.fn()} />
      </form>
    );
    expect(screen.getByLabelText(/Code/)).toHaveAttribute(
      'inputmode',
      'numeric'
    );
    expect(screen.getByLabelText(/Town/)).not.toHaveAttribute('inputmode');
  });

  it('label every control, link hints and errors, and mark optional ones', async () => {
    renderWithProviders(
      <form>
        <TextField
          name="name"
          label="Name"
          hint="As it should print"
          required
          value=""
          onChange={vi.fn()}
        />
        <TextAreaField name="notes" label="Notes" value="" onChange={vi.fn()} />
        <NumberField
          name="count"
          label="How many"
          error="Use a number."
          required
          value="x"
          onChange={vi.fn()}
        />
        <DateField
          name="day"
          label="Day"
          required
          value="2027-01-09"
          onChange={vi.fn()}
          min="2027-01-01"
        />
        <TimeField
          name="start"
          label="Starts at"
          required
          value="09:00"
          onChange={vi.fn()}
        />
      </form>
    );
    const name = screen.getByRole('textbox', { name: 'Name' });
    expect(name).toHaveAccessibleDescription('As it should print');
    expect(name).toBeRequired();
    expect(
      screen.getByRole('textbox', { name: 'Notes (optional)' })
    ).not.toBeRequired();
    const count = screen.getByRole('textbox', { name: 'How many' });
    expect(count).toHaveAttribute('aria-invalid', 'true');
    expect(count).toHaveAttribute('inputmode', 'numeric');
    expect(count).toHaveAccessibleDescription('Use a number.');
    expect(screen.getByLabelText('Day')).toHaveAttribute('type', 'date');
    expect(screen.getByLabelText('Starts at')).toHaveAttribute('step', '900');
    await expectNoAxeViolations();
  });

  it('pass typed text up', async () => {
    const user = userEvent.setup();
    const onChange = vi.fn();
    renderWithProviders(
      <Controlled
        initial=""
        render={(value, set) => (
          <TextField
            name="name"
            label="Name"
            value={value}
            onChange={v => {
              set(v);
              onChange(v);
            }}
          />
        )}
      />
    );
    await user.type(screen.getByRole('textbox', { name: /Name/ }), 'Ana');
    expect(onChange).toHaveBeenLastCalledWith('Ana');
  });

  it('use a native select with a "Pick one" choice', async () => {
    const user = userEvent.setup();
    const onChange = vi.fn();
    renderWithProviders(
      <SelectField
        name="program"
        label="Program"
        required
        value=""
        onChange={onChange}
        options={[
          { value: 'a', label: 'Food Pantry' },
          { value: 'b', label: 'Tutoring' },
        ]}
      />
    );
    const select = screen.getByRole('combobox', { name: 'Program' });
    expect(
      screen.getByRole('option', { name: 'Pick one' })
    ).toBeInTheDocument();
    await user.selectOptions(select, 'b');
    expect(onChange).toHaveBeenCalledWith('b');
  });

  it('show radio cards as one group that arrow keys move through', async () => {
    const user = userEvent.setup();
    renderWithProviders(
      <Controlled
        initial="weekly"
        render={(value, set) => (
          <RadioCards
            name="repeat"
            label="How often"
            hint="Pick one"
            error="Pick one of these."
            required
            value={value}
            onChange={set}
            options={[
              {
                value: 'weekly',
                label: 'Every week',
                hint: 'Same day each week',
                icon: 'repeat',
              },
              { value: 'once', label: 'Just once' },
            ]}
          />
        )}
      />
    );
    const group = screen.getByRole('group', { name: 'How often' });
    expect(group).toHaveAccessibleDescription('Pick one of these. Pick one');
    const weekly = screen.getByRole('radio', { name: 'Every week' });
    expect(weekly).toBeChecked();
    expect(weekly).toHaveAccessibleDescription('Same day each week');
    weekly.focus();
    await user.keyboard('{ArrowDown}');
    expect(screen.getByRole('radio', { name: 'Just once' })).toBeChecked();
    await expectNoAxeViolations();
  });

  it('use a real checkbox with its words beside it', async () => {
    const user = userEvent.setup();
    const onChange = vi.fn();
    renderWithProviders(
      <CheckboxField
        name="skip"
        label="Skip holidays"
        hint="We look up the dates."
        error="Check this."
        checked={false}
        onChange={onChange}
      />
    );
    const box = screen.getByRole('checkbox', { name: /Skip holidays/ });
    expect(box).toHaveAccessibleDescription(
      'Check this. We look up the dates.'
    );
    await user.click(box);
    expect(onChange).toHaveBeenCalledWith(true);
  });

  it('say which files were chosen', async () => {
    const user = userEvent.setup();
    renderWithProviders(
      <Controlled<File[]>
        initial={[]}
        render={(files, set) => (
          <FileField
            name="roster"
            label="Roster"
            files={files}
            onChange={set}
            multiple
            accept=".csv"
          />
        )}
      />
    );
    expect(screen.getByText('No file chosen yet.')).toBeInTheDocument();
    await user.upload(screen.getByLabelText(/Roster/), [
      new File(['a'], 'one.csv'),
      new File(['b'], 'two.csv'),
    ]);
    expect(
      screen.getByText('You chose: one.csv and two.csv')
    ).toBeInTheDocument();
  });
});
