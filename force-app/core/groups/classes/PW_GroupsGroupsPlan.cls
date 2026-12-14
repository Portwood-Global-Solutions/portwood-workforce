/**
 * The people one call adds to a group: who is already in it, who is a new Contact, and who is a
 * minor. It checks the guardian and age rules before anything is saved, then hands back the
 * records to save and the answer to return. It reads and writes nothing itself.
 *
 * A minor (PW_GroupsGroupsRules.isMinor, or anyone added as a Minor) is saved with the role Minor,
 * and their guardian must be in the group or added in the same call. A new minor gets the
 * guardian the caller names (the portal leader); staff name none, so staff add the guardian first.
 */
public inherited sharing class PW_GroupsGroupsPlan {
    private final PW_Volunteer_Group__c target;
    private final Map<Id, PW_Group_Member__c> existingByContact = new Map<Id, PW_Group_Member__c>();
    private final List<PW_MemberInputDto> inputs = new List<PW_MemberInputDto>();
    private final List<Contact> people = new List<Contact>();
    private final List<PW_Group_Member__c> members = new List<PW_Group_Member__c>();
    private Id householdId;
    private Id guardianForNewMinors;
    private Boolean portal = false;

    /**
     * Starts a plan for a group.
     * @param target the group, with its members
     */
    public PW_GroupsGroupsPlan(PW_Volunteer_Group__c target) {
        this(target, target.PW_Members__r);
    }

    /**
     * Starts a plan for a group whose members were read apart: only those the call needs (A46).
     * @param target the group
     * @param existing its members among the people the call names and their guardians
     */
    public PW_GroupsGroupsPlan(PW_Volunteer_Group__c target, List<PW_Group_Member__c> existing) {
        this.target = target;
        for (PW_Group_Member__c member : existing) {
            existingByContact.put(member.PW_Contact__c, member);
        }
    }

    /**
     * Puts new Contacts in a household and makes someone the guardian of new minors (portal calls).
     * In the portal an existing person with no Birthdate whose Guardian is set counts as a minor.
     * @param householdId the household Account new Contacts join, or null
     * @param guardianId the guardian new minors get, or null
     * @return this plan
     */
    public PW_GroupsGroupsPlan forNewPeople(Id householdId, Id guardianId) {
        this.householdId = householdId;
        this.guardianForNewMinors = guardianId;
        this.portal = true;
        return this;
    }

    /**
     * Adds the people a call names. A Contact named twice is added once.
     * @param members the people to add, already checked by PW_GroupsGroupsRules
     * @param known the named Contacts, by Id, already checked to be in the caller's reach
     * @return this plan
     */
    public PW_GroupsGroupsPlan include(List<PW_MemberInputDto> members, Map<Id, Contact> known) {
        Set<Id> seen = new Set<Id>();
        for (PW_MemberInputDto input : members) {
            Boolean isNew = input.contactId == null;
            if (isNew || seen.add(input.contactId)) {
                inputs.add(input);
                people.add(isNew ? newContact(input) : known.get(input.contactId));
            }
        }
        return this;
    }

    /**
     * Refuses a child younger than 13 added as anything but a Minor.
     */
    public void refuseYoungAccounts() {
        for (Integer i = 0; i < inputs.size(); i++) {
            if (
                inputs[i].role != PW_GroupsGroupsRules.ROLE_MINOR &&
                PW_GroupsGroupsRules.isUnder(people[i].Birthdate, PW_GroupsGroupsRules.YOUNGEST_ACCOUNT_AGE)
            ) {
                throw PW_Exception.validation(
                    'PW_Error_Grp_Too_Young',
                    'A child under 13 can only be added as a minor'
                );
            }
        }
    }

    /**
     * Refuses a minor joining without their guardian in the group or in the same call. A new minor
     * first gets the plan's guardian, when it has one.
     */
    public void requireGuardians() {
        Set<Id> present = contactIds();
        present.addAll(existingByContact.keySet());
        for (Integer i = 0; i < inputs.size(); i++) {
            Contact person = people[i];
            if (!isMinorAt(i) || existingByContact.containsKey(person.Id)) {
                continue;
            }
            if (person.Id == null && person.PW_Guardian__c == null) {
                person.PW_Guardian__c = guardianForNewMinors;
            }
            if (!present.contains(person.PW_Guardian__c)) {
                throw PW_Exception.validation(
                    'PW_Error_Grp_Minor_Needs_Guardian',
                    'A minor\'s guardian is not in the group'
                );
            }
        }
    }

    /**
     * The Contacts to save before the Group Members.
     * @return the new Contacts
     */
    public List<Contact> newContacts() {
        List<Contact> contacts = new List<Contact>();
        for (Contact person : people) {
            if (person.Id == null) {
                contacts.add(person);
            }
        }
        return contacts;
    }

    /**
     * The Group Members to save, once the new Contacts have Ids. People already in the group keep the
     * record they have.
     * @return the new Group Members
     */
    public List<PW_Group_Member__c> newMembers() {
        List<PW_Group_Member__c> created = new List<PW_Group_Member__c>();
        members.clear();
        for (Integer i = 0; i < inputs.size(); i++) {
            PW_Group_Member__c member = existingByContact.get(people[i].Id);
            if (member == null) {
                member = new PW_Group_Member__c(
                    PW_Volunteer_Group__c = target.Id,
                    PW_Contact__c = people[i].Id,
                    PW_Member_Type__c = isMinorAt(i) ? PW_GroupsGroupsRules.ROLE_MINOR : inputs[i].role,
                    PW_Joined_On__c = Date.today()
                );
                created.add(member);
            }
            members.add(member);
        }
        return created;
    }

    /**
     * The saved Contacts in the plan.
     * @return their Ids
     */
    public Set<Id> contactIds() {
        Set<Id> ids = new Set<Id>();
        for (Contact person : people) {
            if (person.Id != null) {
                ids.add(person.Id);
            }
        }
        return ids;
    }

    /**
     * One answer per person, after the records are saved.
     * @param withWaiver the Contacts with a current waiver
     * @return the answers, in the order the people were named
     */
    public List<PW_GroupMemberViewDto> views(Set<Id> withWaiver) {
        List<PW_GroupMemberViewDto> answer = new List<PW_GroupMemberViewDto>();
        for (Integer i = 0; i < members.size(); i++) {
            PW_Group_Member__c shown = members[i].clone(true, false, false, false);
            shown.putSObject('PW_Contact__r', people[i]);
            answer.add(PW_GroupsGroupsViews.memberView(shown, withWaiver));
        }
        return answer;
    }

    private Boolean isMinorAt(Integer i) {
        Boolean ward = portal && PW_GroupsGroupsPortalRules.isWardWithNoBirthdate(people[i]);
        return ward ||
            inputs[i].role == PW_GroupsGroupsRules.ROLE_MINOR ||
            PW_GroupsGroupsRules.isMinor(people[i].Birthdate);
    }

    // Sets the household only when there is one, so a user mode insert never writes Account Id blank.
    private Contact newContact(PW_MemberInputDto input) {
        Contact person = new Contact(
            FirstName = String.isBlank(input.firstName) ? null : input.firstName.trim(),
            LastName = input.lastName.trim(),
            Email = String.isBlank(input.email) ? null : input.email.trim(),
            Birthdate = input.birthdate
        );
        if (householdId != null) {
            person.AccountId = householdId;
        }
        return person;
    }
}
