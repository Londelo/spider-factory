export type Ticket = {
    readonly priceCents: number;
    readonly memberTier: 'GOLD' | 'SILVER' | 'NONE';
};

export const calcTicketPriceCents = (ticket: Ticket): number => {
    if (ticket.memberTier === 'GOLD') {
        return Math.round(ticket.priceCents * 0.8);
    }
    if (ticket.memberTier === 'SILVER') {
        return Math.round(ticket.priceCents * 0.9);
    }
    return ticket.priceCents;
};