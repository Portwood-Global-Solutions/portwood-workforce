// Mock data for the Movement 0 demo wizard. It stands in for the shifts
// module's services; nothing here reaches Salesforce. Names and field labels
// are record data (they come from the org, not the message catalog).
import type { FieldSpec } from '@/wizard';

export interface MockRole {
  id: string;
  name: string;
}

export interface MockProgram {
  id: string;
  name: string;
  roles: MockRole[];
  usualRoleId: string;
  usualPlaceId: string;
}

export interface MockPlace {
  id: string;
  name: string;
}

export interface MockShiftHistory {
  programId: string;
  weekday: number;
  start: string;
  end: string;
  people: number;
}

export interface ShiftScheduleData {
  programs: MockProgram[];
  places: MockPlace[];
  history: MockShiftHistory;
  /** Days with no shifts when "Skip holidays" is on, as YYYY-MM-DD. */
  holidays: string[];
}

export const shiftScheduleMock: ShiftScheduleData = {
  programs: [
    {
      id: 'prog-food',
      name: 'Food Pantry',
      roles: [
        { id: 'role-pack', name: 'Pack food boxes' },
        { id: 'role-greet', name: 'Greet guests' },
      ],
      usualRoleId: 'role-pack',
      usualPlaceId: 'place-pantry',
    },
    {
      id: 'prog-tutor',
      name: 'After-School Tutoring',
      roles: [
        { id: 'role-read', name: 'Reading buddy' },
        { id: 'role-math', name: 'Math helper' },
      ],
      usualRoleId: 'role-read',
      usualPlaceId: 'place-library',
    },
    {
      id: 'prog-park',
      name: 'Park Cleanup',
      roles: [{ id: 'role-crew', name: 'Cleanup crew' }],
      usualRoleId: 'role-crew',
      usualPlaceId: 'place-park',
    },
  ],
  places: [
    { id: 'place-pantry', name: 'Main Street Pantry, 120 Main St' },
    { id: 'place-library', name: 'Eastside Library, 44 Elm Ave' },
    { id: 'place-park', name: 'Riverside Park, north gate' },
  ],
  history: {
    programId: 'prog-food',
    weekday: 6,
    start: '09:00',
    end: '12:00',
    people: 6,
  },
  holidays: [
    '2026-12-26',
    '2027-01-01',
    '2027-01-18',
    '2027-02-15',
    '2027-05-31',
    '2027-06-19',
    '2027-07-05',
  ],
};

/** A required custom field an admin added to shifts, as the org would describe it. */
export const mockRequiredShiftFields: FieldSpec[] = [
  {
    kind: 'text',
    name: 'Grant_Number__c',
    label: 'Grant number',
    hint: 'The number your funder gave you for this work.',
    required: true,
    maxLength: 20,
  },
];
