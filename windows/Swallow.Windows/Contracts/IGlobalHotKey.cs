using Swallow.Windows.Domain.Settings;

namespace Swallow.Windows.Contracts;

public interface IGlobalHotKey : IDisposable
{
    HotKeyDefinition? Current { get; }
    bool Register(HotKeyDefinition definition);
}
