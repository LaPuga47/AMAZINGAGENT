import { LightningElement, api } from 'lwc';

// Presentation-only labels for the no-data states HeadroomCardPayload.state can carry.
// These are cosmetic headings for the SAME governed states Apex already returns — they
// introduce no new business meaning, and the explanatory text under them always comes
// verbatim from HeadroomCardPayload.message (the exact text the agent's text answer used).
const NO_DATA_HEADINGS = {
    NONE: 'No Data',
    NOT_CONFIGURED: 'Not Yet Configured',
    NEEDS_INFO: 'More Information Needed',
    AMBIGUOUS: 'Multiple Matches',
    NOT_FOUND: 'Not Found'
};

// Cosmetic badge styling keyed 1:1 off the exact Headroom Status string Apex computed
// (AmaizeBudgetHeadroom.statusFor). No threshold is re-decided here.
const STATUS_BADGE_CLASS = {
    'Headroom Available': 'slds-theme_success',
    'Some Headroom Available': 'slds-theme_warning',
    'Headroom Unavailable': 'slds-theme_error',
    'Not Applicable': 'slds-theme_shade'
};

export default class HeadroomPositionCard extends LightningElement {
    @api value;

    get payload() {
        return this.value || {};
    }

    get hasPosition() {
        return !!this.payload.found;
    }

    get isNoData() {
        return !this.hasPosition;
    }

    get titleText() {
        const p = this.payload;
        const parts = [p.program, p.country].filter(Boolean);
        return parts.length ? parts.join(' — ') : 'Headroom Position';
    }

    get yearText() {
        return this.payload.year || null;
    }

    get noDataHeading() {
        return NO_DATA_HEADINGS[this.payload.state] || 'No Data';
    }

    get noDataMessage() {
        return this.payload.message;
    }

    get statusText() {
        return this.payload.headroomStatus;
    }

    get statusBadgeClass() {
        const cls = STATUS_BADGE_CLASS[this.payload.headroomStatus] || 'slds-theme_shade';
        return `slds-badge slds-var-p-horizontal_small ${cls}`;
    }

    get availableHeadroomText() {
        return this.formatMoney(this.payload.forecastHeadroom);
    }

    get figureRows() {
        const p = this.payload;
        return [
            { key: 'budget', label: 'Budget', value: this.formatMoney(p.budget) },
            { key: 'secured', label: 'Secured Funding', value: this.formatMoney(p.securedFunding) },
            { key: 'likely', label: 'Likely Funding', value: this.formatMoney(p.likelyFunding) },
            { key: 'pipeline', label: 'Pipeline Funding', value: this.formatMoney(p.pipelineFunding) },
            { key: 'forecastFunding', label: 'Forecast Funding', value: this.formatMoney(p.forecastFunding) },
            { key: 'securedHeadroom', label: 'Secured Headroom', value: this.formatMoney(p.securedHeadroom) },
            { key: 'forecastHeadroom', label: 'Forecast Headroom', value: this.formatMoney(p.forecastHeadroom) }
        ];
    }

    get budgetLinesText() {
        const n = this.payload.budgetLinesIncluded;
        if (n === null || n === undefined) {
            return null;
        }
        return `${n} Budget Line${n === 1 ? '' : 's'} included`;
    }

    get hasDataQualityNote() {
        return !!this.payload.dataQualityNote;
    }

    get dataQualityNote() {
        return this.payload.dataQualityNote;
    }

    get hasNextAvailableYear() {
        return !!this.payload.nextAvailableYear;
    }

    get nextAvailableYearText() {
        const p = this.payload;
        return `Next available year: ${p.nextAvailableYear} — approximately ${this.formatMoney(p.nextAvailableHeadroom)}`;
    }

    // Mirrors AmaizeFormat.money's "$1.1M" / "$350K" style so the card reads consistently
    // with the agent's conversational text — pure display formatting, not a calculation.
    formatMoney(value) {
        if (value === null || value === undefined) {
            return null;
        }
        const num = Number(value);
        if (Number.isNaN(num)) {
            return null;
        }
        const isNegative = num < 0;
        const size = Math.abs(num);
        let amountText;
        if (size >= 1000000) {
            amountText = `${this.trimZeros((size / 1000000).toFixed(2))}M`;
        } else if (size >= 1000) {
            amountText = `${Math.round(size / 1000)}K`;
        } else {
            amountText = `${Math.round(size)}`;
        }
        const iso = this.payload.currencyIsoCode;
        const symbol = !iso || iso.toUpperCase() === 'USD' ? '$' : `${iso.toUpperCase()} `;
        const text = `${symbol}${amountText}`;
        return isNegative ? `-${text}` : text;
    }

    trimZeros(text) {
        if (text.indexOf('.') === -1) {
            return text;
        }
        return text.replace(/0+$/, '').replace(/\.$/, '');
    }
}