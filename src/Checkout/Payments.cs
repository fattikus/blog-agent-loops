namespace Checkout;

public sealed record ChargeRequest(string CustomerId, decimal Amount, string IdempotencyKey);

public sealed record Charge(string ChargeId, string CustomerId, decimal Amount, string IdempotencyKey);

public sealed class PaymentTimeoutException() : Exception("The payment provider did not respond in time.");

public interface IPaymentProvider
{
    Task<Charge> ChargeAsync(ChargeRequest request, CancellationToken ct = default);
}

// Behaves like real providers: a repeated idempotency key returns the original charge instead of creating a new one.
public sealed class FakePaymentProvider : IPaymentProvider
{
    private readonly List<Charge> _charges = [];
    private int _timeoutsToSimulate;

    public IReadOnlyList<Charge> Charges => _charges;

    // The charge is recorded, but the caller never hears about it.
    public void TimeOutAfterNextCharge() => _timeoutsToSimulate++;

    public Task<Charge> ChargeAsync(ChargeRequest request, CancellationToken ct = default)
    {
        var existing = _charges.FirstOrDefault(c => c.IdempotencyKey == request.IdempotencyKey);
        if (existing is not null)
            return Task.FromResult(existing);

        var charge = new Charge($"ch_{_charges.Count + 1}", request.CustomerId, request.Amount, request.IdempotencyKey);
        _charges.Add(charge);

        if (_timeoutsToSimulate > 0)
        {
            _timeoutsToSimulate--;
            throw new PaymentTimeoutException();
        }

        return Task.FromResult(charge);
    }
}
