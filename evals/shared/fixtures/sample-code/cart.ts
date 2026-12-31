export type LineItem = {
    readonly sku: string;
    readonly unitPriceCents: number;
    readonly quantity: number;
};

export const calcLineTotalCents = (item: LineItem): number =>
    item.unitPriceCents * item.quantity;