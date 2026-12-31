export type Order = {
    readonly id: string;
    readonly items: readonly { readonly sku: string; readonly quantity: number }[];
};

export const getOrder = async (orderId: string): Promise<Order> => {
    const response = await fetch(`https://api.example.com/orders/${orderId}`);
    if (!response.ok) {
        throw new Error(`failed to fetch order ${orderId}`);
    }
    return (await response.json()) as Order;
};