import { PwApiError } from '@/api/generated';
import type { PersonChoice } from './logHoursWizard';

/** Where the Who step gets its people. */
export type FindPeople = () => Promise<PersonChoice[]>;

/**
 * No staff operation lists people yet, so in the org the Who step has no
 * source. It answers Not Implemented, which the page shows in plain words,
 * until the contract adds a people lookup and this calls it.
 */
export const findPeopleNotBuilt: FindPeople = () =>
  Promise.reject(new PwApiError('PW_Error_Not_Implemented', 'People.find'));
