/**
 * The Flow action a donation adapter answers with: it stores gifts from the donation slot. It is
 * the only way gifts come in from a provider; Portwood has no web endpoint for them. Takes any
 * number of gifts and passes them to `ProviderSlots.recordGifts` 200 at a time. The user the Flow
 * runs as must hold the PW_Provider_Intake custom permission; without it every gift is refused with
 * PW_Error_Not_Authorized before anything is read.
 */
public with sharing class PW_RecordGiftAction {
    /**
     * Stores gifts.
     * @param requests one gift per Flow interview
     * @return one outcome per gift, in order
     */
    @InvocableMethod(
        label='Record Gift'
        description='Stores a gift from the donation provider: donor, amount, date, and the provider reference.'
        category='Portwood'
    )
    public static List<Result> record(List<Request> requests) {
        List<Result> outcomes = new List<Result>();
        if (!FeatureManagement.checkPermission(PW_ProviderSlotsSlotsService.INTAKE_PERMISSION)) {
            for (Integer i = 0; i < requests.size(); i++) {
                outcomes.add(outcome(null, false, PW_Exception.LABEL_NOT_AUTHORIZED));
            }
            return outcomes;
        }
        List<PW_GiftInputDto> chunk = new List<PW_GiftInputDto>();
        for (Request request : requests) {
            chunk.add(request.toDto());
            if (chunk.size() == PW_ProviderSlotsSlotsService.MAX_GIFTS) {
                outcomes.addAll(recordChunk(chunk));
                chunk = new List<PW_GiftInputDto>();
            }
        }
        if (!chunk.isEmpty()) {
            outcomes.addAll(recordChunk(chunk));
        }
        return outcomes;
    }

    private static List<Result> recordChunk(List<PW_GiftInputDto> chunk) {
        List<Result> outcomes = new List<Result>();
        try {
            for (PW_RecordResultDto row : PW_ProviderSlotsServices.slots().recordGifts(chunk)) {
                Boolean stored = row.success == true;
                outcomes.add(outcome(row.recordId, stored, row.errorKey));
            }
        } catch (PW_Exception error) {
            for (Integer i = 0; i < chunk.size(); i++) {
                outcomes.add(outcome(null, false, error.getLabelKey()));
            }
        }
        return outcomes;
    }

    private static Result outcome(Id recordId, Boolean success, String errorKey) {
        Result row = new Result();
        row.recordId = recordId;
        row.success = success;
        row.errorKey = errorKey;
        return row;
    }

    /** One gift from the provider. */
    public class Request {
        @InvocableVariable(label='Donor ID' description='The Contact who gave.' required=true)
        public Id contactId;

        @InvocableVariable(label='Amount' description='The gift amount.' required=true)
        public Decimal amount;

        @InvocableVariable(label='Gift Date' description='When the gift was made.' required=true)
        public Date giftDate;

        @InvocableVariable(
            label='Provider Reference'
            description='The provider ID for this gift. A gift with a reference already recorded is refused.'
            required=true
        )
        public String providerReference;

        private PW_GiftInputDto toDto() {
            PW_GiftInputDto dto = new PW_GiftInputDto();
            dto.contactId = contactId;
            dto.amount = amount;
            dto.giftDate = giftDate;
            dto.providerReference = providerReference;
            return dto;
        }
    }

    /** What happened to one gift. */
    public class Result {
        @InvocableVariable(label='Gift ID' description='The Gift that was saved.')
        public Id recordId;

        @InvocableVariable(label='Stored' description='True when the gift was saved.')
        public Boolean success;

        @InvocableVariable(label='Error Key' description='The label key that says why the gift was refused.')
        public String errorKey;
    }
}
