using Swallow.Windows.Domain.Settings;

namespace Swallow.Windows.Contracts;

public interface ISettingsStore
{
    AppSettings Load();
    void Save(AppSettings settings);
}
